import Combine
import Foundation
import WebKit

/// 在页面里求值：现在是不是 Cloudflare 的整页验证
let challengeTest = "(!!window._cf_chl_opt || document.title.includes('Just a moment'))"

/// 要令牌时验证框还没给出新的
let notVerified = "人机验证还没通过"

/// 人机验证页现在的样子
public enum VerificationStatus: Equatable, Sendable {
    /// 页面还在加载
    case loading
    /// 出了验证框
    case widget
    /// Cloudflare 的整页验证
    case fullPage
    case passed
    /// 页面出了错，reason 是给用户看的原因
    case failed(String)
}

/// 要过人机验证的站点网页：view 放进界面验证才能运行，state 记着它现在的样子
@MainActor
public protocol VerificationPage: AnyObject {
    var view: WKWebView { get }
    var state: VerificationState { get }
}

extension VerificationPage {
    public var status: VerificationStatus { state.status }
}

/// 验证页的状态：出错以后只有 `restart` 才离开出错；显示验证页的界面盯着它
public final class VerificationState: ObservableObject {
    @Published public private(set) var status = VerificationStatus.loading

    /// 页面报告它现在的样子，已经出错时不改
    func report(_ next: VerificationStatus) {
        if case .failed = status { return }
        status = next
    }

    func fail(_ reason: String) {
        status = .failed(reason)
    }

    /// 页面重新加载
    func restart() {
        status = .loading
    }
}

/// 站点的 Cloudflare 人机验证：接口要的验证令牌（`openTokens`）和隐藏网页碰到的整页验证都交给这里。
/// 正在跑的验证页（`attached`）界面都要挂上，网页才会运行；等了一会儿还没通过、要用户点的（`asking`）由界面亮出第一个
public final class HumanVerification: ObservableObject {
    /// 正在跑的验证页，界面都要挂上
    @Published public private(set) var attached: [any VerificationPage] = []

    /// 等了一会儿还没通过、要用户点的验证页，界面亮出第一个
    @Published public private(set) var asking: [any VerificationPage] = []

    private let webViews: WebViews
    @Published private var cancelled: Set<ObjectIdentifier> = []

    init(webViews: WebViews) {
        self.webViews = webViews
    }

    /// 给当前账号的表单（发邮箱验证码、改密码）打开一份验证令牌，验证马上在后台开始，用完关掉
    public func openTokens() -> VerificationTokens {
        openTokens(on: webViews.currentStore)
    }

    /// 打开一份验证令牌，验证框的网页建在 store 这套网页数据上（登录用这次登录自己的那套）
    func openTokens(on store: WKWebsiteDataStore) -> VerificationTokens {
        VerificationTokens(verification: self, store: store)
    }

    /// 用户取消了 page 的验证
    public func cancel(_ page: any VerificationPage) {
        cancelled.insert(ObjectIdentifier(page))
    }

    func tokenPage(on store: WKWebsiteDataStore) -> TokenPage {
        TokenPage(webViews: webViews, store: store)
    }

    func attach(_ page: any VerificationPage) {
        attached.append(page)
    }

    func detach(_ page: any VerificationPage) {
        attached.removeAll { $0 === page }
    }

    /// 等 page 通过验证，等了 `verificationQuiet` 还没通过就交给界面亮出来；出错时抛出带原因的错误，用户取消时抛出 `verificationCancelled`
    func pass(_ page: any VerificationPage) async throws {
        if page.status == .passed { return }
        let attachedHere = !attached.contains { $0 === page }
        if attachedHere { attach(page) }
        let key = ObjectIdentifier(page)
        cancelled.remove(key)
        let reveal = Task {
            try await Task.sleep(for: verificationQuiet)
            asking.append(page)
        }
        defer {
            reveal.cancel()
            asking.removeAll { $0 === page }
            cancelled.remove(key)
            if attachedHere { detach(page) }
        }
        while true {
            if cancelled.contains(key) { throw DataError.verificationCancelled }
            switch page.status {
            case .passed: return
            case .failed(let reason): throw DataError.site(reason)
            default: break
            }
            await nextChange(page.state.objectWillChange.merge(with: $cancelled.dropFirst().map { _ in }))
            try Task.checkCancellation()
        }
    }
}

/// 等 changes 发出一次：它在值改之前发出，等到的时候值已经改好；所在的任务取消时不再等
@MainActor
func nextChange<Changes: Publisher>(_ changes: Changes) async where Changes.Output == Void, Changes.Failure == Never {
    for await _ in changes.values { return }
}

/// 发邮箱验证码这类接口要的验证令牌：打开时验证就在后台开始，用的时候多半已经通过；用完 `close`
public final class VerificationTokens {
    private let verification: HumanVerification
    private let store: WKWebsiteDataStore
    private var page: TokenPage

    init(verification: HumanVerification, store: WKWebsiteDataStore) {
        self.verification = verification
        self.store = store
        page = verification.tokenPage(on: store)
        verification.attach(page)
    }

    /// 取一个令牌，页面出过错时换一个新的；取消、出错时抛出带原因的错误
    func take() async throws -> String {
        if case .failed = page.status {
            stop(page)
            page = verification.tokenPage(on: store)
            verification.attach(page)
        }
        try await verification.pass(page)
        return try page.take()
    }

    public func close() {
        stop(page)
    }

    private func stop(_ page: TokenPage) {
        verification.detach(page)
        page.destroy()
    }
}
