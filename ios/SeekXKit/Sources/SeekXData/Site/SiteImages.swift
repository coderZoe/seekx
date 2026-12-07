@_spi(SiteAccess) import SeekXCore
import SwiftDraw
import UIKit

/// 显示站点图片用的加载：和页面请求一样带网页的浏览器标识和当前账号的 Cookie，照网页带上来源，http 的地址改用 https 去取。
/// 下载的图存进磁盘，头像和表情、别的图各存一份：头像照站点给的有效期，别的图存下就一直用；解好的图在内存里留一些
public final class SiteImages {
    private let site: SiteClient
    private let webViews: WebViews
    private let reused: URLSession
    private let photos: URLSession
    private let decoded = NSCache<NSString, UIImage>()

    init(site: SiteClient, webViews: WebViews) {
        self.site = site
        self.webViews = webViews
        reused = Self.session(cache: "images", bytes: reusedImageCacheBytes)
        photos = Self.session(cache: "photos", bytes: photoCacheBytes)
        decoded.totalCostLimit = decodedImageCacheBytes
    }

    /// 这个地址的图，取不到或解不出来时为 nil
    public func image(_ address: String) async -> UIImage? {
        if let shown = decoded.object(forKey: address as NSString) { return shown }
        guard let url = Self.secure(address) else { return nil }
        let avatar = NodeSeek.isAvatarUrl(url.absoluteString)
        var request = URLRequest(url: url, cachePolicy: avatar ? .useProtocolCachePolicy : .returnCacheDataElseLoad)
        request.setValue("\(NodeSeek.baseUrl)/", forHTTPHeaderField: "Referer")
        request.setValue(try? await webViews.userAgent(), forHTTPHeaderField: "User-Agent")
        let cookies = site.session.cookies
        if let cookie = await cookies.header(for: url) { request.setValue(cookie, forHTTPHeaderField: "Cookie") }
        let session = NodeSeek.isAvatarOrStickerUrl(url.absoluteString) ? reused : photos
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            await cookies.save(from: http, for: http.url ?? url)
            guard let image = await Self.decode(data, svg: http.mimeType == "image/svg+xml", scale: UITraitCollection.current.displayScale) else { return nil }
            decoded.setObject(image, forKey: address as NSString, cost: Int(image.size.width * image.size.height * image.scale * image.scale * 4))
            return image
        } catch {
            if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
                Diagnostics.networkFailed(Diagnostics.place(of: url), "图片没取到：\(error.localizedDescription)")
            }
            return nil
        }
    }

    /// 磁盘里存的图片占多少字节，两份加起来
    public var storedBytes: Int {
        (reused.configuration.urlCache?.currentDiskUsage ?? 0) + (photos.configuration.urlCache?.currentDiskUsage ?? 0)
    }

    /// 扔掉内存和磁盘里存的图片
    public func clear() {
        decoded.removeAllObjects()
        reused.configuration.urlCache?.removeAllCachedResponses()
        photos.configuration.urlCache?.removeAllCachedResponses()
    }

    /// 取图的连接，磁盘缓存放在 app 的缓存目录里叫 cache 的那一份，最多 bytes 字节；Cookie 不交给系统，每次自己带
    private static func session(cache: String, bytes: Int) -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForRequest = siteRequestTimeout
        configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: bytes, directory: URL.cachesDirectory.appending(path: cache))
        return URLSession(configuration: configuration)
    }

    /// 写成 http 的地址改用 https 去取，和浏览器对 https 页面里 http 图片的做法一样，取不到也不退回 http
    private static func secure(_ address: String) -> URL? {
        guard var parts = URLComponents(string: address) else { return nil }
        if parts.scheme == "http" { parts.scheme = "https" }
        return parts.url
    }

    /// 在后台把图解出来，显示时不用再解。SVG（站点给没设头像的人的默认头像就是，地址照样以 .png 结尾）系统解不了，
    /// 按它自己的大小、屏幕的倍数画成位图
    @concurrent
    private nonisolated static func decode(_ data: Data, svg: Bool, scale: CGFloat) async -> UIImage? {
        if svg { return SVG(data: data)?.rasterize(scale: scale) }
        return await UIImage(data: data)?.byPreparingForDisplay()
    }
}
