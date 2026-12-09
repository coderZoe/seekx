@_spi(SiteAccess) import SeekXCore
import CoreGraphics
import Foundation
import ImageIO
import Observation
import UIKit

private let loginMessage = "登录后才能编辑资料"

/// 选好的头像原图：image 已经摆正、可能缩小过；minSide 是裁的正方形在 image 上最小多大（像素）：网页最多放大到原图一个像素对头像一个像素
nonisolated public final class AvatarSource: Sendable {
    public let image: CGImage
    public let minSide: CGFloat

    init(image: CGImage, minSide: CGFloat) {
        self.image = image
        self.minSide = minSide
    }
}

/// 在 `AvatarSource.image` 上裁的正方形，单位是它的像素
nonisolated public struct AvatarCrop: Hashable, Sendable {
    public let left: CGFloat
    public let top: CGFloat
    public let side: CGFloat

    public init(left: CGFloat, top: CGFloat, side: CGFloat) {
        self.left = left
        self.top = top
        self.side = side
    }
}

/// 我的资料，照网页设置页的"个人信息"：Bio、签名、Readme 三项一起存，头像单独上传；存好或换了头像后 revision 加一，我的主页看到后重新取
@Observable
public final class MyProfile {
    public private(set) var revision = 0

    @ObservationIgnored private let site: SiteClient
    @ObservationIgnored private let sessionStore: SessionStore
    @ObservationIgnored private let images: SiteImages

    init(site: SiteClient, sessionStore: SessionStore, images: SiteImages) {
        self.site = site
        self.sessionStore = sessionStore
        self.images = images
    }

    public func load() async throws -> Introduction {
        let uid = try sessionStore.requireUser(loginMessage).uid
        return try await site.read(NodeSeek.introductionUrl(uid)) { try NodeSeek.parseIntroduction($0) }
    }

    /// 改一项再存：三项在站点上是一起存的，所以先取站点上现在的三项，用 change 只改正在改的那一项再交，
    /// 别处（比如网页上）这期间改过的另两项不会被盖掉；交之前照网页检查签名，返回存好的三项
    public func save(_ change: (Introduction) -> Introduction) async throws -> Introduction {
        let next = change(try await load())
        if let problem = NodeSeek.signatureProblem(next.signature) { throw DataError.checkFailed(problem) }
        try NodeSeek.checkIntroductionSaved(try await site.post(NodeSeek.introductionRequest(next)))
        revision += 1
        return next
    }

    /// 读出选的图（load 从相册取，type 是它的 MIME 类型），照网页检查能不能当头像：不是图片、太大、太小时抛出带网页原话的错
    public func openAvatar(type: String?, _ load: () async throws -> Data?) async throws -> AvatarSource {
        guard let bytes = try await load() else { throw DataError.image("读不到这张图片") }
        if let problem = NodeSeek.avatarFileProblem(type: type, bytes: bytes.count) { throw DataError.image(problem) }
        return try await Self.decode(bytes)
    }

    /// 照网页裁成 `NodeSeek.avatarSize` 见方的 PNG 上传，成功后各处显示的我的头像换成新的，返回裁好的头像
    public func uploadAvatar(_ source: AvatarSource, crop: AvatarCrop) async throws -> UIImage {
        let uid = try sessionStore.requireUser(loginMessage).uid
        guard let (avatar, png) = await Self.render(source.image, crop) else { throw DataError.image("头像生成失败") }
        try NodeSeek.checkAvatarUploaded(status: try await site.send(NodeSeek.avatarRequest(png: png)).code)
        await images.refresh(NodeSeek.avatarUrl(uid))
        revision += 1
        return avatar
    }

    /// 读出图片、摆正，长边超过 `avatarDecodeMaxSide` 的缩小；原图太小时抛出网页的原话
    @concurrent
    private nonisolated static func decode(_ bytes: Data) async throws -> AvatarSource {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            throw DataError.image("无法识别的图片格式")
        }
        // 方向是 5～8 时图要转 90 度，摆正后宽高对调
        let turned = ((properties[kCGImagePropertyOrientation] as? Int) ?? 1) >= 5
        let (uprightWidth, uprightHeight) = turned ? (height, width) : (width, height)
        if let problem = NodeSeek.avatarSizeProblem(width: uprightWidth, height: uprightHeight) { throw DataError.image(problem) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(uprightWidth, uprightHeight), avatarDecodeMaxSide),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw DataError.image("无法识别的图片格式")
        }
        // 读出来的图比原图缩小了几倍，裁的最小范围跟着缩小
        let shrink = CGFloat(image.width) / CGFloat(uprightWidth)
        return AvatarSource(image: image, minSide: CGFloat(NodeSeek.avatarSize) * shrink)
    }

    /// 把裁的那块画进头像大小的透明底上，和网页一样
    @concurrent
    private nonisolated static func render(_ image: CGImage, _ crop: AvatarCrop) async -> (UIImage, Data)? {
        let size = NodeSeek.avatarSize
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        context.interpolationQuality = .high
        let scale = CGFloat(size) / crop.side
        // 画布的原点在左下角：整张图放大 scale 倍，裁的那块正好落在画布上
        let drawn = CGRect(
            x: -crop.left * scale,
            y: -(CGFloat(image.height) - crop.top - crop.side) * scale,
            width: CGFloat(image.width) * scale,
            height: CGFloat(image.height) * scale
        )
        context.draw(image, in: drawn)
        guard let result = context.makeImage() else { return nil }
        let avatar = UIImage(cgImage: result)
        guard let png = avatar.pngData() else { return nil }
        return (avatar, png)
    }
}
