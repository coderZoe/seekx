@_spi(SiteAccess) import SeekXCore
import Foundation

private let httpNotFound = 404
/// 读网页时的 Accept，和 app 里的网页打开站点页面时发的一样（2026-12-07 实测）
private let htmlAccept = "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8"
private let jsonAccept = "application/json, text/plain, */*"

/// 过了人机验证、再发一次还被 Cloudflare 拦下时给用户看的说明
private let stillChallenged = "站点仍要求人机验证，请稍后再试"

/// 站点的一次回复。challenged 表示是 Cloudflare 的验证页，location 是要跳转去的地址
struct SiteReply {
    let code: Int
    let text: String
    let challenged: Bool
    let location: String?
    let response: HTTPURLResponse

    func header(_ name: String) -> String? { response.value(forHTTPHeaderField: name) }
}

/// 一套网页数据上的访问：它的 Cookie，和被 Cloudflare 拦下时在这套网页数据里过验证的 `ChallengePass`
final class WebSession {
    let webData: UUID?
    let cookies: SiteCookies
    private let challenge: ChallengePass

    /// 换了账号，这一套不再用了
    private(set) var closed = false

    init(webData: UUID?, cookies: SiteCookies, challenge: ChallengePass) {
        self.webData = webData
        self.cookies = cookies
        self.challenge = challenge
    }

    /// 在 sentAt 发出的请求被 Cloudflare 拦下了：打开 url 过验证；这一套不再用了时不过
    func pass(_ url: URL, sentAt: ContinuousClock.Instant) async throws {
        if closed { throw DataError.site(accountSwitched) }
        try await challenge.pass(url, sentAt: sentAt)
    }

    /// 不再用这一套：之后的写请求不再发出，正在过的验证停下
    func close() {
        closed = true
        challenge.stop()
    }
}

/// 访问站点：读和写都由 app 直接发，带上站点网页发同样请求时浏览器会带的请求头；被 Cloudflare 拦下时在这套网页数据里过验证，过了再发一次。
/// 每个请求发出前都先领名额。默认在当前账号那套网页数据上（`session`），登录时在这次登录的那一套上；一个请求从发出到收到 Cookie 都用发出时的那一套
final class SiteClient {
    private let webViews: WebViews
    private let webData: WebData
    private let tokens: SiteTokenStore
    private let pacer: RequestPacer
    private let verification: HumanVerification

    /// 各套网页数据共用的连接：Cookie 不交给系统管，每个请求按它那套网页数据自己带、自己收
    private let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForRequest = siteRequestTimeout
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    /// 现在这套网页数据上的访问，换账号时整套换掉
    private(set) var session: WebSession

    init(webViews: WebViews, webData: WebData, tokens: SiteTokenStore, pacer: RequestPacer, verification: HumanVerification) {
        self.webViews = webViews
        self.webData = webData
        self.tokens = tokens
        self.pacer = pacer
        self.verification = verification
        session = Self.session(on: webData.selected, webViews: webViews, webData: webData, pacer: pacer, verification: verification)
    }

    /// 换成 next 这一套：之后的请求和新建的站点网页都用它；返回原来那一套，由调用的地方关掉
    func use(_ next: WebSession) -> WebSession {
        let old = session
        webData.selected = next.webData
        session = next
        return old
    }

    /// 这套网页数据上的访问，交给 `use` 换成它，或者用完由调用的地方关掉
    func open(_ id: UUID?) -> WebSession {
        Self.session(on: id, webViews: webViews, webData: webData, pacer: pacer, verification: verification)
    }

    private static func session(on id: UUID?, webViews: WebViews, webData: WebData, pacer: RequestPacer, verification: HumanVerification) -> WebSession {
        WebSession(
            webData: id,
            cookies: SiteCookies(webData.store(id).httpCookieStore),
            challenge: ChallengePass(webViews: webViews, pacer: pacer, verification: verification, webData: id)
        )
    }

    /// 读取一个地址，在后台用 parse 解析。on 是在哪一套网页数据上读，默认当前这一套
    func read<T: Sendable>(_ address: SiteAddress, on: WebSession? = nil, parse: @escaping @Sendable (String) throws -> T) async throws -> T {
        let text = try await get(address, on: on ?? session)
        return try await parsed(text, parse)
    }

    /// 依次读取几个地址，在后台把它们的内容一起交给 parse，顺序和 addresses 一样
    func read<T: Sendable>(_ addresses: [SiteAddress], parse: @escaping @Sendable ([String]) throws -> T) async throws -> T {
        let on = session
        var texts: [String] = []
        for address in addresses {
            texts.append(try await get(address, on: on))
        }
        return try await parsed(texts, parse)
    }

    /// 这个地址跳转去哪里，不跟着跳；没有跳转或页面不存在时返回 nil
    func redirectTarget(_ address: SiteAddress) async throws -> String? {
        let on = session
        let reply = try await exchange(on, request(address), retries: readRetries, followRedirects: false, page: address.isPage)
        if let location = reply.location { return location }
        if reply.code == httpNotFound || (200..<300).contains(reply.code) { return nil }
        throw DataError.site("站点暂时无法访问")
    }

    /// 发写请求，返回站点的回复，由调用的地方解析。on 是在哪一套网页数据上发，默认当前这一套
    func post(_ request: SiteRequest, on: WebSession? = nil) async throws -> String {
        try await send(request, on: on).text
    }

    /// 和 `post` 一样发写请求，连状态码一起返回，给按状态码判断成没成的写操作用。照站点网页带上请求头、签名和令牌，回复里给了新令牌就存下；
    /// 被限速拒绝时不重发；这一套网页数据已经不用了时不发出
    func send(_ request: SiteRequest, on: WebSession? = nil) async throws -> SiteReply {
        let on = on ?? session
        if on.closed { throw DataError.site(accountSwitched) }
        let url = NodeSeek.baseUrl + request.path
        let stored = tokens.read(on.webData)
        var post = URLRequest(url: URL(string: url)!)
        post.httpMethod = "POST"
        for (name, value) in NodeSeek.pageHeaders { post.setValue(value, forHTTPHeaderField: name) }
        for (name, value) in request.headers { post.setValue(value, forHTTPHeaderField: name) }
        if request.signed {
            post.setValue(NodeSeek.requestSign(method: "POST", url: url, userAgent: try await webViews.userAgent(), body: request.body ?? ""), forHTTPHeaderField: NodeSeek.signHeader)
        }
        for (name, value) in NodeSeek.tokenHeaders(request.tokens, stored) { post.setValue(value, forHTTPHeaderField: name) }
        let (body, type) = payload(request)
        post.httpBody = body
        post.setValue(type, forHTTPHeaderField: "Content-Type")
        let reply = try await exchange(on, post, retries: 0, followRedirects: true, page: false)
        if let renewed = NodeSeek.renewedTokens(request.tokens, stored, header: reply.header) {
            tokens.write(on.webData, renewed)
        }
        return reply
    }

    private func get(_ address: SiteAddress, on: WebSession) async throws -> String {
        var request = request(address)
        if address.signed {
            request.setValue(NodeSeek.requestSign(method: "GET", url: address.url, userAgent: try await webViews.userAgent(), body: ""), forHTTPHeaderField: NodeSeek.signHeader)
        }
        return try body(try await exchange(on, request, retries: readRetries, followRedirects: true, page: address.isPage))
    }

    /// 发出去，page 表示打开的是网页；被 Cloudflare 拦下时在 on 这套网页数据里打开这个地址过验证，过了再发一次，还被拦下就报错。
    /// 被站点限速拒绝时让名额减速再发，最多 retries 次
    private func exchange(_ on: WebSession, _ request: URLRequest, retries: Int, followRedirects: Bool, page: Bool) async throws -> SiteReply {
        let sentAt = ContinuousClock.now
        let reply = try await limited(retries) { try await self.execute(request, on: on, followRedirects: followRedirects, page: page) }
        guard reply.challenged else { return reply }
        try await on.pass(request.url!, sentAt: sentAt)
        let again = try await limited(retries) { try await self.execute(request, on: on, followRedirects: followRedirects, page: page) }
        if again.challenged { throw DataError.site(stillChallenged) }
        return again
    }

    /// 读到的正文。页面不存在时抛出 `gone`，站点说了不接受的原因时抛出带原话的 SiteRefusal
    private func body(_ reply: SiteReply) throws -> String {
        if (200..<300).contains(reply.code) { return reply.text }
        if reply.code == httpNotFound { throw DataError.gone("页面不存在") }
        throw NodeSeek.refusal(reply.text) ?? DataError.site("站点暂时无法访问")
    }

    /// 发出去，被站点限速拒绝时让名额减速再发，最多 retries 次，还不行就报站点繁忙；Cloudflare 的验证页不算限速
    private func limited(_ retries: Int, _ send: () async throws -> SiteReply) async throws -> SiteReply {
        for _ in 0...retries {
            let reply = try await send()
            if reply.challenged || !NodeSeek.isRateLimited(status: reply.code) { return reply }
            await pacer.refused()
            Diagnostics.rateLimited(SiteWork.current.name, await pacer.currentRate)
        }
        throw DataError.busy
    }

    /// 领到名额再发原生请求：带上网页的浏览器标识和这套网页数据的 Cookie，收到的 Cookie 交回给它；站点把请求跳去禁止扫描的提醒页时不跟过去，报站点的原话。
    /// 语言（Accept-Language）由系统按手机的语言加上，和网页发的一样（2026-12-07 中文、英文两种都实测过）
    private func execute(_ request: URLRequest, on: WebSession, followRedirects: Bool, page: Bool) async throws -> SiteReply {
        try await pacer.acquire(SiteWork.current, page: page)
        var request = request
        let url = request.url!
        request.setValue(try await webViews.userAgent(), forHTTPHeaderField: "User-Agent")
        if let cookie = await on.cookies.header(for: url) { request.setValue(cookie, forHTTPHeaderField: "Cookie") }
        let redirects = Redirects(cookies: on.cookies, follows: followRedirects)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request, delegate: redirects)
        } catch let error as URLError {
            // 请求所在的任务被取消时，系统报的是"已取消"的网络错误：照取消往上报，不算网络出错
            if error.code == .cancelled, Task.isCancelled { throw CancellationError() }
            Diagnostics.networkFailed(Diagnostics.place(of: url), "\(error.code.rawValue)：\(error.localizedDescription)")
            throw error
        }
        if redirects.scanBlocked { throw DataError.site(NodeSeek.scanWarning) }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        await on.cookies.save(from: http, for: http.url ?? url)
        let text = String(decoding: data, as: UTF8.self)
        return SiteReply(
            code: http.statusCode,
            text: text,
            challenged: NodeSeek.isChallenge(status: http.statusCode, body: text, cfMitigated: http.value(forHTTPHeaderField: "cf-mitigated")),
            location: (300..<400).contains(http.statusCode) ? http.value(forHTTPHeaderField: "Location") : nil,
            response: http
        )
    }

    /// 读网页时和浏览器一样要 HTML，读接口时要 JSON
    private func request(_ address: SiteAddress) -> URLRequest {
        var request = URLRequest(url: URL(string: address.url)!)
        switch address {
        case .page: request.setValue(htmlAccept, forHTTPHeaderField: "Accept")
        case .api: request.setValue(jsonAccept, forHTTPHeaderField: "Accept")
        }
        return request
    }

    /// 写请求的内容和类型：JSON 照网页不带字符集；表单照网页的 FormData
    private func payload(_ request: SiteRequest) -> (Data, String) {
        guard let form = request.form else { return (Data((request.body ?? "").utf8), NodeSeek.jsonType) }
        return form.multipart()
    }

    /// 发往站点以外（NodeImage 图床、开奖用的 drand）的请求，带网页的浏览器标识；sendsCookies 为 true 时（图床）带上现在这套网页数据的 Cookie、
    /// 收下回复里的 Cookie，为 false 时（drand）一概不带不收。不领站点的名额，也不过站点的人机验证。返回状态码和回复的文字
    func outside(_ request: URLRequest, sendsCookies: Bool) async throws -> (code: Int, text: String) {
        let on = session
        var request = request
        let url = request.url!
        request.setValue(try await webViews.userAgent(), forHTTPHeaderField: "User-Agent")
        if sendsCookies, let cookie = await on.cookies.header(for: url) { request.setValue(cookie, forHTTPHeaderField: "Cookie") }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request, delegate: sendsCookies ? Redirects(cookies: on.cookies, follows: true) : nil)
        } catch let error as URLError {
            if error.code == .cancelled, Task.isCancelled { throw CancellationError() }
            Diagnostics.networkFailed(Diagnostics.place(of: url), "\(error.code.rawValue)：\(error.localizedDescription)")
            throw error
        }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if sendsCookies { await on.cookies.save(from: http, for: http.url ?? url) }
        return (http.statusCode, String(decoding: data, as: UTF8.self))
    }

    /// 在后台解析，不占着界面
    @concurrent
    private nonisolated func parsed<Input: Sendable, T: Sendable>(_ input: Input, _ parse: @Sendable (Input) throws -> T) async throws -> T {
        try parse(input)
    }
}

/// 一个请求的跳转：收下跳转回复里的 Cookie，跳去的地址带上该带的 Cookie；跳去禁止扫描的提醒页时停下；follows 为 false 时不跟着跳
private final class Redirects: NSObject, URLSessionTaskDelegate {
    private let cookies: SiteCookies
    private let follows: Bool

    /// 站点要把请求跳去禁止扫描的提醒页
    private(set) var scanBlocked = false

    init(cookies: SiteCookies, follows: Bool) {
        self.cookies = cookies
        self.follows = follows
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
        if let from = response.url { await cookies.save(from: response, for: from) }
        if NodeSeek.scanBlocked(response.value(forHTTPHeaderField: "Location")) != nil {
            scanBlocked = true
            return nil
        }
        guard follows, let url = request.url else { return nil }
        var next = request
        next.setValue(await cookies.header(for: url), forHTTPHeaderField: "Cookie")
        return next
    }
}
