import Foundation
import Observation
import WebKit

/// 原生请求被 Cloudflare 拦下时，在 webData 这套网页数据里过验证：隐藏网页打开被拦下的那个地址，等 Cloudflare 的整页验证通过
/// （要用户点时交给 `HumanVerification` 亮出来），通过后发的通行 Cookie 就在这套网页数据里，原生请求共用。
/// 同一时间只过一次；排着队的请求发出以后已经过过一次的，跟着那一次的结果，不再打开。打开页面先领名额
final class ChallengePass {
    /// 过的一次验证：什么时候结束的，没过成时的原因
    private struct Attempt {
        let endedAt: ContinuousClock.Instant
        let failure: Error?
    }

    private let webViews: WebViews
    private let pacer: RequestPacer
    private let verification: HumanVerification
    private let webData: UUID?
    private var last: Attempt?
    private var running: Task<Void, Never>?
    private var page: ChallengePage?

    init(webViews: WebViews, pacer: RequestPacer, verification: HumanVerification, webData: UUID?) {
        self.webViews = webViews
        self.pacer = pacer
        self.verification = verification
        self.webData = webData
    }

    /// 在 sentAt 发出的请求被拦下了：那之后已经过过一次的跟着那一次的结果，没有就打开 url 过一次。
    /// 没过成时抛出带原因的错误，用户取消时抛出 `verificationCancelled`
    func pass(_ url: URL, sentAt: ContinuousClock.Instant) async throws {
        while let running {
            await running.value
        }
        if let last, last.endedAt > sentAt {
            if let failure = last.failure { throw failure }
            return
        }
        let attempt = Task { await self.attempt(url) }
        running = attempt
        await attempt.value
        running = nil
        if let failure = last?.failure { throw failure }
    }

    /// 这套网页数据不再用了：正在过的验证停下
    func stop() {
        page?.fail(accountSwitched)
    }

    /// 打开 url 过一次验证并记下结果
    private func attempt(_ url: URL) async {
        do {
            try await verify(url)
            last = Attempt(endedAt: .now, failure: nil)
        } catch {
            last = Attempt(endedAt: .now, failure: error)
        }
    }

    private func verify(_ url: URL) async throws {
        try await webViews.ensureSiteReachable(directBlocksChallenge)
        let page = ChallengePage(view: webViews.site(webData))
        self.page = page
        defer {
            if self.page === page { self.page = nil }
            page.destroy()
        }
        try await load(page, url)
        try await verification.pass(page)
    }

    /// 打开 url，等它第一次加载完；没加载出来时抛出带原因的错误，等太久算网络出错
    private func load(_ page: ChallengePage, _ url: URL) async throws {
        try await pacer.acquire(SiteWork.current, page: true)
        page.view.load(URLRequest(url: url))
        let deadline = Task {
            try await Task.sleep(for: challengePageLoadTimeout)
            page.timedOut = true
        }
        defer { deadline.cancel() }
        while !page.loaded {
            if case .failed(let reason) = page.status { throw DataError.site(reason) }
            if page.timedOut {
                Diagnostics.networkFailed(Diagnostics.place(of: url), "过人机验证的网页等不到加载完")
                throw URLError(.timedOut)
            }
            await changed { _ = page.loaded; _ = page.status; _ = page.timedOut }
            try Task.checkCancellation()
        }
    }
}

/// 过验证的网页：每次加载完先看是不是整页验证，再报告样子
@Observable
final class ChallengePage: VerificationPage {
    let view: WKWebView
    @ObservationIgnored private let state = VerificationState()
    @ObservationIgnored private let navigation = SiteNavigation()

    /// 第一次加载完了
    private(set) var loaded = false

    /// 等第一次加载完等得太久了
    var timedOut = false

    var status: VerificationStatus { state.status }

    init(view: WKWebView) {
        self.view = view
        navigation.onFinished = { [weak self] view in
            Task { @MainActor in
                let full = (try? await view.evaluateJavaScript(challengeTest) as? Bool) ?? false
                self?.state.report(full ? .fullPage : .passed)
                self?.loaded = true
            }
        }
        navigation.onLoadFailed = { [weak self] reason in self?.fail(reason) }
        navigation.onGone = { [weak self] in self?.fail(pageGoneMessage) }
        view.navigationDelegate = navigation
    }

    /// 没打开、没过成：正在等的加载和验证都结束，reason 是给用户看的原因
    func fail(_ reason: String) {
        state.fail(reason)
    }

    func destroy() {
        view.stopLoading()
        view.navigationDelegate = nil
    }
}
