@_spi(SiteAccess) import SeekXCore
import Foundation

nonisolated private let httpNotModified = 304
/// 回复里没写有效期、只写了最后修改时间时，按它到回复时间的几分之一估有效期（RFC 9111 4.2.2 建议的十分之一）
nonisolated private let heuristicFraction = 0.1

/// 站点图片存在磁盘上的两份：头像和表情一份，别的图一份，按地址存原样的回复，满了系统先删最久没用的。
/// 头像照站点给的有效期（HTTP 缓存的规则），过了有效期带上核对用的头去问站点，没换就接着用；别的图存下就一直用。
/// 读写磁盘的都在后台做，不占着界面
nonisolated final class ImageCache: Sendable {
    private let reused = URLCache(memoryCapacity: 0, diskCapacity: reusedImageCacheBytes, directory: URL.cachesDirectory.appending(path: "images"))
    private let photos = URLCache(memoryCapacity: 0, diskCapacity: photoCacheBytes, directory: URL.cachesDirectory.appending(path: "photos"))
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter
    }()

    /// 存下的这张图，没存过时为 nil
    @concurrent
    func stored(_ url: URL) async -> CachedURLResponse? {
        cache(for: url).cachedResponse(for: URLRequest(url: url))
    }

    /// 存下的这一份现在还能直接用：别的图一直能用，头像要还在有效期里
    func usable(_ stored: CachedURLResponse, for url: URL) -> Bool {
        guard NodeSeek.isAvatarUrl(url.absoluteString) else { return true }
        guard let response = stored.response as? HTTPURLResponse else { return false }
        return isFresh(response)
    }

    /// 给问站点的请求带上核对用的头：存下的那份的 ETag 和最后修改时间，站点没换图时回 304
    func addValidators(_ request: inout URLRequest, from stored: CachedURLResponse) {
        guard let response = stored.response as? HTTPURLResponse else { return }
        if let tag = response.value(forHTTPHeaderField: "ETag") { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
        if let modified = response.value(forHTTPHeaderField: "Last-Modified") { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
    }

    /// 站点的回复：取到了新图（存下来，站点说不能存的不存），或者站点说没换（304，存下的那份换上新的有效期接着用）。返回要用的图，回复不是这两种时为 nil
    @concurrent
    func accept(_ data: Data, _ response: HTTPURLResponse, for url: URL, stored: CachedURLResponse?) async -> CachedURLResponse? {
        let key = URLRequest(url: url)
        if response.statusCode == httpNotModified, let stored, let old = stored.response as? HTTPURLResponse {
            let headers = (old.allHeaderFields as? [String: String] ?? [:]).merging(response.allHeaderFields as? [String: String] ?? [:]) { _, new in new }
            guard let renewed = HTTPURLResponse(url: url, statusCode: old.statusCode, httpVersion: nil, headerFields: headers) else { return stored }
            let refreshed = CachedURLResponse(response: renewed, data: stored.data)
            cache(for: url).storeCachedResponse(refreshed, for: key)
            return refreshed
        }
        guard (200..<300).contains(response.statusCode) else { return nil }
        let fetched = CachedURLResponse(response: response, data: data)
        if !directives(response).keys.contains("no-store") { cache(for: url).storeCachedResponse(fetched, for: key) }
        return fetched
    }

    /// 磁盘里存的图片占多少字节，两份加起来
    @concurrent
    func storedBytes() async -> Int {
        reused.currentDiskUsage + photos.currentDiskUsage
    }

    func clear() {
        reused.removeAllCachedResponses()
        photos.removeAllCachedResponses()
    }

    /// 头像和表情存在一份里，别的图存在另一份里
    private func cache(for url: URL) -> URLCache {
        NodeSeek.isAvatarOrStickerUrl(url.absoluteString) ? reused : photos
    }

    /// 回复现在还新不新（RFC 9111 4.2）：已经过了多久（回复的时间到现在，加上 Age）比有效期短。有效期看 Cache-Control 的 max-age，
    /// 没写时是 Expires 减回复时间，都没写时按最后修改时间估；写了 no-cache 的要问过站点才能用
    private func isFresh(_ response: HTTPURLResponse) -> Bool {
        let control = directives(response)
        if control.keys.contains("no-cache") || control.keys.contains("no-store") { return false }
        guard let date = headerDate(response, "Date") else { return false }
        let age = max(0, Date.now.timeIntervalSince(date)) + (response.value(forHTTPHeaderField: "Age").flatMap(TimeInterval.init) ?? 0)
        let lifetime: TimeInterval
        if let maxAge = control["max-age"].flatMap({ $0.flatMap(TimeInterval.init) }) {
            lifetime = maxAge
        } else if let expires = headerDate(response, "Expires") {
            lifetime = expires.timeIntervalSince(date)
        } else if let modified = headerDate(response, "Last-Modified") {
            lifetime = date.timeIntervalSince(modified) * heuristicFraction
        } else {
            lifetime = 0
        }
        return age < lifetime
    }

    /// Cache-Control 里的每一项，名字小写，值去掉引号（没有值的为 nil）
    private func directives(_ response: HTTPURLResponse) -> [String: String?] {
        var result: [String: String?] = [:]
        for part in (response.value(forHTTPHeaderField: "Cache-Control") ?? "").split(separator: ",") {
            let pair = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let name = pair.first?.lowercased(), !name.isEmpty else { continue }
            result.updateValue(pair.count > 1 ? pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"")) : nil, forKey: name)
        }
        return result
    }

    private func headerDate(_ response: HTTPURLResponse, _ header: String) -> Date? {
        response.value(forHTTPHeaderField: header).flatMap(dateFormatter.date(from:))
    }
}
