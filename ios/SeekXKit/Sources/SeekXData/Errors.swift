@_spi(SiteAccess) import SeekXCore
import Foundation

/// 数据层出的错，message 都能直接给用户看
nonisolated public enum DataError: Error, Equatable {
    /// 访问站点失败
    case site(String)
    /// 页面不存在，或者已经没有查看权限，重试也没用
    case gone(String)
    /// 请求太快，站点一再拒绝
    case busy
    /// 转出星辰的请求没等到站点的回话，站点可能已经转了
    case transferUnanswered
    /// 用户取消了人机验证
    case verificationCancelled
    /// 这个操作要先登录
    case loginRequired(String)
    /// 照网页先在本机做的检查没过，message 是网页的原话
    case checkFailed(String)
    /// 图床或要上传的图片出了问题
    case image(String)
    /// NodeImage 的登录失效了，要重新授权
    case imageLoginRequired

    var message: String {
        switch self {
        case .site(let message), .gone(let message), .loginRequired(let message), .checkFailed(let message), .image(let message): message
        case .busy: "站点繁忙，稍后再试"
        case .transferUnanswered: "没收到站点的回复，请先到星辰记录里核对"
        case .verificationCancelled: "人机验证已取消"
        case .imageLoginRequired: "NodeImage 登录已失效，请重新授权"
        }
    }
}

/// 一件事没做成：what 是这件事，cause 是没做成的原因
nonisolated struct Failure: Error {
    let what: String
    let cause: Error
}

/// 做 body，没做成时包成 `Failure`，给用户看的说明前面带上这件事的名字
func failing<T>(_ what: String, _ body: () async throws -> T) async throws -> T {
    do {
        return try await body()
    } catch is CancellationError {
        throw CancellationError()
    } catch {
        throw Failure(what: what, cause: error)
    }
}

/// 做 send（发转出星辰的请求、看站点收下没有），没等到站点的回话时抛出 `transferUnanswered`
func transferring(_ send: () async throws -> Void) async throws {
    do {
        try await send()
    } catch {
        throw error.leavesUnknown ? DataError.transferUnanswered : error
    }
}

/// 没连上、没握完手的网络错误，请求肯定没到站点（连接途中超时、断开的，`Transport` 都报 cannotConnectToHost）
nonisolated private let neverSent: Set<URLError.Code> = [
    .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .callIsActive, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost,
    .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
]

/// 网页的渲染进程意外退出时给用户看的说明
nonisolated let pageGoneMessage = "网页意外退出，请重试"

/// 网络出错时给用户看的说明
nonisolated let networkTrouble = "网络连接异常"

/// 被站点要求整页验证，过验证的网页照手机的网络连不上站点（直连只管原生请求；iOS 17 之前网页走不了 App 代理）
let pagesBlockedChallenge = "网页连不上站点，过不了整页验证，请在手机上开代理后再试"

/// 绑 Telegram，放登录组件的站点网页照手机的网络连不上站点
let pagesBlockedTelegram = "网页连不上站点，绑不了 Telegram，请在手机上开代理后再试"

/// 换账号前发起、换完才轮到的写请求不再发出，给用户看的说明
nonisolated let accountSwitched = "已经换了账号，没有发出"

/// 站点的回复读不懂时给用户看的说明
nonisolated private let unreadable = "站点返回异常"

nonisolated extension Error {
    /// 给用户看的错误说明，只说一句结果：带着的说明、网络出错、回复读不懂，或者哪件事没做成
    public var userMessage: String {
        switch self {
        case let failure as Failure: failure.cause.explainsItself ? failure.cause.userMessage : "\(failure.what)失败"
        case let error as DataError: error.message
        case let refusal as SiteRefusal: refusal.message
        case is URLError: networkTrouble
        case is UnreadableReply: unreadable
        default: "出错了"
        }
    }

    /// 内容已经不存在或者没有查看权限，重试也没用
    public var isGone: Bool {
        if case .gone = self as? DataError { return true }
        return false
    }

    /// 转出星辰的请求没等到站点的回话，转没转说不准
    public var isUnanswered: Bool { self as? DataError == .transferUnanswered }

    /// 站点收没收到说不准：请求发出去以后断了，或者回复读不懂。站点回了话的是准的，没连上、没握完手的肯定没发出去
    fileprivate var leavesUnknown: Bool {
        if let error = self as? URLError { return !neverSent.contains(error.code) }
        return self is UnreadableReply
    }

    /// 自己就说得清怎么了，包在 `Failure` 里时说它自己的：带着说明，或者网络出错
    fileprivate var explainsItself: Bool {
        self is DataError || self is SiteRefusal || self is URLError
    }
}
