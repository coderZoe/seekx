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

/// 一个身份的访问：它带的 Cookie、发写请求要带的站点令牌，和被 Cloudflare 拦下时过验证的 `ChallengePass`。
/// 账号的访问 Cookie 和令牌存在账号记录里；一次登录的访问都只在内存里，登录成了由 `Login` 交给账号。challenge 为 nil 的访问被拦下时不过验证
final class WebSession {
    let cookies: any CookieStorage
    let tokens: SessionTokens
    private let challenge: ChallengePass?

    /// 换了账号或登录结束了，这个访问不再用了
    private(set) var closed = false

    init(cookies: any CookieStorage, tokens: SessionTokens, challenge: ChallengePass?) {
        self.cookies = cookies
        self.tokens = tokens
        self.challenge = challenge
    }

    /// 在 sentAt 发出的请求被 Cloudflare 拦下了：打开 url 过验证；这个访问不再用了、或者不过验证时抛出
    func pass(_ url: URL, sentAt: ContinuousClock.Instant) async throws {
        if closed { throw DataError.site(accountSwitched) }
        guard let challenge else { throw DataError.site(stillChallenged) }
        try await challenge.pass(url, sentAt: sentAt)
    }

    /// 不再用这个访问：之后的写请求不再发出，正在过的验证停下
    func close() {
        closed = true
        challenge?.stop()
    }
}

/// 一个访问用的站点令牌：账号的换了新令牌就存进账号记录，一次登录的只留在这次登录的内存里，登录成了才交给账号
final class SessionTokens {
    private(set) var current: SiteTokens
    private let save: (SiteTokens) -> Void

    init(_ current: SiteTokens, save: @escaping (SiteTokens) -> Void) {
        self.current = current
        self.save = save
    }

    /// 只在内存里的一份，开始时什么令牌都没有
    static func inMemory() -> SessionTokens {
        SessionTokens(SiteTokens()) { _ in }
    }

    /// 换成 next
    func update(_ next: SiteTokens) {
        current = next
        save(next)
    }
}

/// 访问站点：读和写都由 app 直接发，带上站点网页发同样请求时浏览器会带的请求头；被 Cloudflare 拦下时在临时网页里过验证，过了再发一次。
/// 每个请求发出前都先领名额。默认用当前身份的访问（`session`），登录时用这次登录自己的访问（`openSignIn`）；一个请求从发出到收到 Cookie 都用发出时的那一个
final class SiteClient {
    private let webViews: WebViews
    private let sessionStore: SessionStore
    private let pacer: RequestPacer
    private let verification: HumanVerification
    private let connections: Connections

    /// 当前身份的访问，换账号时整个换掉
    private(set) var session: WebSession

    init(webViews: WebViews, sessionStore: SessionStore, pacer: RequestPacer, verification: HumanVerification, connections: Connections) {
        self.webViews = webViews
        self.sessionStore = sessionStore
        self.pacer = pacer
        self.verification = verification
        self.connections = connections
        session = Self.open(sessionStore.session.account?.uid, sessionStore, webViews, pacer, verification)
    }

    /// 换成 owner 的访问（账号的 uid，nil 是没登录）：之后的请求都用它；返回原来那个访问，由调用的地方关掉
    func use(_ owner: Int?) -> WebSession {
        let old = session
        session = Self.open(owner, sessionStore, webViews, pacer, verification)
        return old
    }

    /// 一次登录自己的访问：Cookie 和令牌都只在内存里，登录结束跟着消失，用完由调用的地方关掉
    func openSignIn() -> WebSession {
        let cookies = MemoryCookies()
        return WebSession(cookies: cookies, tokens: .inMemory(), challenge: challenge(for: cookies))
    }

    /// 只带着 cookies 的访问：Cookie 和令牌都只在内存里，被 Cloudflare 拦下时不过验证；用完由调用的地方关掉
    func openInMemory(_ cookies: [SiteCookie]) -> WebSession {
        WebSession(cookies: MemoryCookies(cookies), tokens: .inMemory(), challenge: nil)
    }

    private func challenge(for cookies: any CookieStorage) -> ChallengePass {
        ChallengePass(webViews: webViews, pacer: pacer, verification: verification, cookies: cookies)
    }

    private static func open(_ owner: Int?, _ sessionStore: SessionStore, _ webViews: WebViews, _ pacer: RequestPacer, _ verification: HumanVerification) -> WebSession {
        let cookies = AccountCookies(owner: owner, sessionStore: sessionStore)
        let tokens = owner.flatMap(sessionStore.account).map { account in
            SessionTokens(account.tokens) { [weak sessionStore] in sessionStore?.updateTokens(of: account.uid, $0) }
        }
        let challenge = ChallengePass(webViews: webViews, pacer: pacer, verification: verification, cookies: cookies)
        return WebSession(cookies: cookies, tokens: tokens ?? .inMemory(), challenge: challenge)
    }

    /// 读取一个地址，在后台用 parse 解析。on 是用哪个访问读，默认当前这个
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

    /// 发写请求，返回站点的回复，由调用的地方解析。on 是用哪个访问发，默认当前这个
    func post(_ request: SiteRequest, on: WebSession? = nil) async throws -> String {
        try await send(request, on: on).text
    }

    /// 和 `post` 一样发写请求，连状态码一起返回，给按状态码判断成没成的写操作用。照站点网页带上请求头、签名和令牌，回复里给了新令牌就存下；
    /// 被限速拒绝时不重发；轮到它时这个访问已经不用了就不发出
    func send(_ request: SiteRequest, on: WebSession? = nil) async throws -> SiteReply {
        let on = on ?? session
        let url = NodeSeek.baseUrl + request.path
        let stored = on.tokens.current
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
            on.tokens.update(renewed)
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

    /// 发出去，page 表示打开的是网页；被 Cloudflare 拦下时由 on 打开这个地址过验证，过了再发一次，还被拦下就报错。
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

    /// 发原生请求：带上网页的浏览器标识，每一跳领到名额再发，Cookie 用这个访问的（见 `transfer`）；领到时 on 已经不用了的写请求不发出。
    /// 语言（Accept-Language）由系统按手机的语言加上，和网页发的一样（2026-12-07 中文、英文两种都实测过），经连接库发的照系统加的补上（`LibraryHeaders`）
    private func execute(_ request: URLRequest, on: WebSession, followRedirects: Bool, page: Bool) async throws -> SiteReply {
        var request = request
        request.setValue(try await webViews.userAgent(), forHTTPHeaderField: "User-Agent")
        let (data, http) = try await transfer(request, cookies: on.cookies, follows: followRedirects) { hop in
            try await self.pacer.acquire(SiteWork.current, page: page)
            if on.closed, hop.httpMethod == "POST" { throw DataError.site(accountSwitched) }
        }
        let text = String(decoding: data, as: UTF8.self)
        return SiteReply(
            code: http.statusCode,
            text: text,
            challenged: NodeSeek.isChallenge(cfMitigated: http.value(forHTTPHeaderField: "cf-mitigated")),
            location: http.redirectLocation,
            response: http
        )
    }

    /// 发出去，照浏览器的规则跟着跳转：每一跳发出前先把它交给 before（站点请求在这里领名额），带上 cookies 里该带的 Cookie、收下回复里的
    /// （cookies 为 nil 时一概不带不收）；站点把请求跳去禁止扫描的提醒页时不跟过去，报站点的原话。follows 为 false 时不跟着跳，交回跳转的回复
    func transfer(_ request: URLRequest, cookies: (any CookieStorage)?, follows: Bool, before: (URLRequest) async throws -> Void = { _ in }) async throws -> (Data, HTTPURLResponse) {
        var request = request
        for _ in 0...redirectLimit {
            try await before(request)
            guard let url = request.url else { throw URLError(.badURL) }
            if let cookies { request.setValue(cookies.header(for: url), forHTTPHeaderField: "Cookie") }
            let (data, http) = try await send(request)
            cookies?.save(from: http, for: url)
            guard let location = http.redirectLocation else { return (data, http) }
            if NodeSeek.scanBlocked(location) != nil { throw DataError.site(NodeSeek.scanWarning) }
            guard follows, let next = request.redirected(to: location, status: http.statusCode) else { return (data, http) }
            request = next
        }
        throw URLError(.httpTooManyRedirects)
    }

    /// 照现在走的路发一次；所在的任务被取消时照取消往上报，网络出错时记下来
    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await connections.send(request)
        } catch let error as URLError {
            // 请求所在的任务被取消时，报的是"已取消"的网络错误：照取消往上报，不算网络出错
            if error.code == .cancelled, Task.isCancelled { throw CancellationError() }
            if let url = request.url { Diagnostics.networkFailed(Diagnostics.place(of: url), "\(error.code.rawValue)：\(error.localizedDescription)") }
            throw error
        }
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

    /// 发往站点以外（NodeImage 图床、开奖用的 drand）的请求，带网页的浏览器标识；带上 cookies 里该带的、收下回复里的，为 nil 时一概不带不收。
    /// 不领站点的名额，也不过站点的人机验证。返回状态码和回复的文字
    func outside(_ request: URLRequest, cookies: (any CookieStorage)? = nil) async throws -> (code: Int, text: String) {
        var request = request
        request.setValue(try await webViews.userAgent(), forHTTPHeaderField: "User-Agent")
        let (data, http) = try await transfer(request, cookies: cookies, follows: true)
        return (http.statusCode, String(decoding: data, as: UTF8.self))
    }

    /// 在后台解析，不占着界面
    @concurrent
    private nonisolated func parsed<Input: Sendable, T: Sendable>(_ input: Input, _ parse: @Sendable (Input) throws -> T) async throws -> T {
        try parse(input)
    }
}

extension URLRequest {
    /// 照浏览器的规则（Fetch 标准）跳去 location：相对地址按这次请求的地址补全；301、302 的 POST 和 303 的非 GET 改成不带正文的 GET，
    /// 307、308 原样再发。地址读不出来时为 nil
    func redirected(to location: String, status: Int) -> URLRequest? {
        guard let base = url, let target = URL(string: location, relativeTo: base)?.absoluteURL else { return nil }
        var next = self
        next.url = target
        let method = httpMethod ?? "GET"
        if (status == 303 && method != "GET" && method != "HEAD") || ((status == 301 || status == 302) && method == "POST") {
            next.httpMethod = "GET"
            next.httpBody = nil
            next.setValue(nil, forHTTPHeaderField: "Content-Type")
            next.setValue(nil, forHTTPHeaderField: "Content-Length")
        }
        return next
    }
}

extension HTTPURLResponse {
    /// 跳转回复（3xx）里要跳去的地址，不是跳转时为 nil
    var redirectLocation: String? {
        (300..<400).contains(statusCode) ? value(forHTTPHeaderField: "Location") : nil
    }
}
