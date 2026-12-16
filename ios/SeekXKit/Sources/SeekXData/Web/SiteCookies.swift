import Foundation
import WebKit

/// 一套网页数据的 Cookie 给原生请求用：和那套网页数据里的网页共用一份，以网页那边为准。原生请求发出前从这里取要带的 Cookie，收到的交给它
final class SiteCookies {
    private let store: WKHTTPCookieStore

    init(_ store: WKHTTPCookieStore) {
        self.store = store
    }

    /// 发往 url 的请求要带的 Cookie 头，没有时为 nil：域名、路径、https、有没有过期都照浏览器的规则（RFC 6265）
    func header(for url: URL) async -> String? {
        let now = Date.now
        let cookies = await store.allCookies().filter { $0.matches(url, at: now) }
        return HTTPCookie.requestHeaderFields(with: cookies)["Cookie"]
    }

    /// 收下 url 的回复里给的 Cookie
    func save(from response: HTTPURLResponse, for url: URL) async {
        let fields = response.allHeaderFields.reduce(into: [String: String]()) { fields, field in
            if let name = field.key as? String, let value = field.value as? String { fields[name] = value }
        }
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url) {
            await store.setCookie(cookie)
        }
    }

    /// 这套网页数据里所有的 Cookie
    func all() async -> [HTTPCookie] {
        await store.allCookies()
    }

    /// 清掉这套网页数据里所有的 Cookie
    func clear() async {
        for cookie in await store.allCookies() {
            await store.deleteCookie(cookie)
        }
    }

    /// 这套网页数据里的 Cookie 整个换成 cookies
    func replace(with cookies: [HTTPCookie]) async {
        await clear()
        for cookie in cookies {
            await store.setCookie(cookie)
        }
    }
}

extension HTTPCookie {
    /// 这个 Cookie 要不要带给 url：没过期、域名对得上（带点的是整个域名，不带点的只认这个主机）、路径是它的前缀、https 才带的只带给 https
    nonisolated func matches(_ url: URL, at now: Date) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        if let expires = expiresDate, expires <= now { return false }
        if isSecure, url.scheme != "https" { return false }
        let domain = self.domain.lowercased()
        let domainMatches = domain.hasPrefix(".")
            ? host == String(domain.dropFirst()) || host.hasSuffix(domain)
            : host == domain
        guard domainMatches else { return false }
        let requestPath = url.path().isEmpty ? "/" : url.path()
        return requestPath == path || requestPath.hasPrefix(path.hasSuffix("/") ? path : path + "/")
    }
}
