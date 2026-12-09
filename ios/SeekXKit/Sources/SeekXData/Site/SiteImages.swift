@_spi(SiteAccess) import SeekXCore
import AVFoundation
import CoreImage
import ImageIO
import Observation
import SwiftDraw
import UIKit
import UniformTypeIdentifiers

/// 显示站点图片用的加载：和页面请求一样带网页的浏览器标识和当前账号的 Cookie，照网页带上来源，http 的地址改用 https 去取。
/// 下载的图存进磁盘，头像和表情、别的图各存一份：头像照站点给的有效期，别的图存下就一直用；解好的图在内存里留一些。
/// 动图（多帧的 GIF、APNG）除了解好的第一帧，还交出原始数据，由显示的地方一帧帧播放；视频表情（带透明背景的视频）编成 APNG 交出去
@Observable
public final class SiteImages {
    /// 解好的一张图：still 是静态的样子（动图是第一帧），animation 是动图的原始数据，不是动图时为 nil
    public typealias Picture = (still: UIImage, animation: Data?)

    /// 内存里留着的一张解好的图
    private final class Decoded {
        let picture: Picture

        init(_ picture: Picture) {
            self.picture = picture
        }
    }

    /// 每个地址向站点核对出换了几次图（`refresh`）；显示的地方看着它，换了一次就重新取一次
    public private(set) var versions: [String: Int] = [:]

    private let site: SiteClient
    private let webViews: WebViews
    private let pacer: RequestPacer
    private let reused: URLSession
    private let photos: URLSession
    private let decoded = NSCache<NSString, Decoded>()

    init(site: SiteClient, webViews: WebViews, pacer: RequestPacer) {
        self.site = site
        self.webViews = webViews
        self.pacer = pacer
        reused = Self.session(cache: "images", bytes: reusedImageCacheBytes)
        photos = Self.session(cache: "photos", bytes: photoCacheBytes)
        decoded.totalCostLimit = decodedImageCacheBytes
    }

    /// 这个地址的图，取不到或解不出来时为 nil。maxPixelWidth 不为 nil 时，比它宽的图缩到这么宽再解：正文里的大图只解到显示用得上的大小
    public func image(_ address: String, maxPixelWidth: Int? = nil) async -> Picture? {
        // 换过图的地址，解好的旧图不再用
        let key = "\(address)#\(maxPixelWidth.map(String.init) ?? "")@\(versions[address] ?? 0)"
        if let shown = decoded.object(forKey: key as NSString) { return shown.picture }
        guard let file = await fetch(address) else { return nil }
        let svg = file.mimeType == "image/svg+xml"
        let video = file.mimeType?.hasPrefix("video/") == true
        let result = video ? await Self.decodeVideo(file.data) : await Self.decode(file.data, svg: svg, scale: UITraitCollection.current.displayScale, maxPixelWidth: maxPixelWidth)
        guard let picture = result else { return nil }
        let still = picture.still
        let cost = Int(still.size.width * still.size.height * still.scale * still.scale * 4) + (picture.animation?.count ?? 0)
        decoded.setObject(Decoded(picture), forKey: key as NSString, cost: cost)
        return picture
    }

    /// 这个地址的图原来的文件（存进相册用），和显示时取的是同一份，存过的不再下载；取不到时为 nil
    public func original(_ address: String) async -> Data? {
        await fetch(address)?.data
    }

    /// 向站点核对这张图有没有换：不用存下的那份、直接问站点，所以先领名额；取到的和存下的不一样时记一次换图（`versions`），显示着的跟着重新取
    public func refresh(_ address: String) async {
        guard let url = Self.secure(address) else { return }
        let stored = session(for: url).configuration.urlCache?.cachedResponse(for: URLRequest(url: url))?.data
        guard (try? await pacer.acquire(SiteWork.current, page: false)) != nil,
              let file = await fetch(address, fresh: true), file.data != stored
        else { return }
        versions[address, default: 0] += 1
    }

    /// 取图的文件和它的格式：存下过的直接用，fresh 为 true 时不用存下的、直接问站点，取到的照样存下
    private func fetch(_ address: String, fresh: Bool = false) async -> (data: Data, mimeType: String?)? {
        guard let url = Self.secure(address) else { return nil }
        let avatar = NodeSeek.isAvatarUrl(url.absoluteString)
        let policy: URLRequest.CachePolicy = fresh ? .reloadIgnoringLocalCacheData : avatar ? .useProtocolCachePolicy : .returnCacheDataElseLoad
        var request = URLRequest(url: url, cachePolicy: policy)
        request.setValue("\(NodeSeek.baseUrl)/", forHTTPHeaderField: "Referer")
        request.setValue(try? await webViews.userAgent(), forHTTPHeaderField: "User-Agent")
        let cookies = site.session.cookies
        if let cookie = await cookies.header(for: url) { request.setValue(cookie, forHTTPHeaderField: "Cookie") }
        do {
            let (data, response) = try await session(for: url).data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            await cookies.save(from: http, for: http.url ?? url)
            return (data, http.mimeType)
        } catch {
            if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
                Diagnostics.networkFailed(Diagnostics.place(of: url), "图片没取到：\(error.localizedDescription)")
            }
            return nil
        }
    }

    /// 头像和表情存在一份里，别的图存在另一份里
    private func session(for url: URL) -> URLSession {
        NodeSeek.isAvatarOrStickerUrl(url.absoluteString) ? reused : photos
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
    /// 按它自己的大小、屏幕的倍数画成位图。比 maxPixelWidth 宽的图按比例缩到这么宽，照片里写的方向照样转正。不止一帧的是动图，原始数据一起交出去
    @concurrent
    private nonisolated static func decode(_ data: Data, svg: Bool, scale: CGFloat, maxPixelWidth: Int?) async -> Picture? {
        if svg {
            guard let drawing = SVG(data: data) else { return nil }
            return (drawing.rasterize(scale: scale), nil)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let animation = CGImageSourceGetCount(source) > 1 ? data : nil
        if let maxPixelWidth, let longest = fittedLongestSide(source, maxPixelWidth) {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: longest,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { (UIImage(cgImage: $0), animation) }
        }
        guard let still = await UIImage(data: data)?.byPreparingForDisplay() else { return nil }
        return (still, animation)
    }

    /// 视频表情解成动图：读出每一帧（带透明），编成循环播放的 APNG，第一帧是静态的样子；解不了时为 nil。
    /// 系统读视频要文件，先写进临时目录，读完删掉
    @concurrent
    private nonisolated static func decodeVideo(_ data: Data) async -> Picture? {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        guard (try? data.write(to: file)) != nil else { return nil }
        defer { try? FileManager.default.removeItem(at: file) }
        let asset = AVURLAsset(url: file)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let frameRate = try? await track.load(.nominalFrameRate), frameRate > 0,
              let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }
        let context = CIContext()
        var frames: [CGImage] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let image = CIImage(cvPixelBuffer: buffer)
            if let frame = context.createCGImage(image, from: image.extent) { frames.append(frame) }
        }
        guard reader.status == .completed, let first = frames.first else { return nil }
        let animation = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(animation, UTType.png.identifier as CFString, frames.count, nil) else { return nil }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
        let delay = [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: 1 / Double(frameRate)]] as CFDictionary
        for frame in frames { CGImageDestinationAddImage(destination, frame, delay) }
        guard CGImageDestinationFinalize(destination) else { return nil }
        return (UIImage(cgImage: first), animation as Data)
    }

    /// 图转正以后比 maxPixelWidth 宽时，缩到这么宽的话最长的一边有多少像素；不用缩时为 nil
    private nonisolated static func fittedLongestSide(_ source: CGImageSource, _ maxPixelWidth: Int) -> Int? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        // 方向是 5 到 8 时，照片转正后宽高对调
        let turned = (properties[kCGImagePropertyOrientation] as? Int).map { (5...8).contains($0) } ?? false
        let shownWidth = turned ? height : width
        guard shownWidth > maxPixelWidth, maxPixelWidth > 0 else { return nil }
        return Int((Double(max(width, height)) * Double(maxPixelWidth) / Double(shownWidth)).rounded(.up))
    }
}
