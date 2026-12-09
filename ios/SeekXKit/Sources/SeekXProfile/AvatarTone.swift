import CoreGraphics
import UIKit

/// 取色时把头像缩到这么大见方，够看出主色
nonisolated private let sampleSize = 32
nonisolated private let hueGroups = 12

/// 饱和度和亮度低于这些的像素算没有颜色，不参与取色
nonisolated private let minSaturation: CGFloat = 0.2
nonisolated private let minBrightness: CGFloat = 0.15

/// 有颜色的像素不到这个比例时，当作头像没有颜色
nonisolated private let minColoredShare = 0.05

/// 头像的主色，头像几乎没有颜色时为 nil：缩成 32 见方，按色相把有颜色的像素分成 12 组，每个像素按饱和度乘亮度计分，
/// 取得分最高那组的平均色相和饱和度，亮度拉满
@concurrent
nonisolated func avatarTone(_ image: UIImage) async -> UIColor? {
    guard let source = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
    let drawn = pixels.withUnsafeMutableBytes { buffer in
        guard let context = CGContext(
            data: buffer.baseAddress, width: sampleSize, height: sampleSize, bitsPerComponent: 8, bytesPerRow: sampleSize * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.interpolationQuality = .medium
        context.draw(source, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))
        return true
    }
    guard drawn else { return nil }
    var weight = [CGFloat](repeating: 0, count: hueGroups)
    var hueSum = [CGFloat](repeating: 0, count: hueGroups)
    var saturationSum = [CGFloat](repeating: 0, count: hueGroups)
    var colored = 0
    for start in stride(from: 0, to: pixels.count, by: 4) where pixels[start + 3] >= 128 {
        let alpha = CGFloat(pixels[start + 3])
        let (hue, saturation, brightness) = hsb(
            red: CGFloat(pixels[start]) / alpha,
            green: CGFloat(pixels[start + 1]) / alpha,
            blue: CGFloat(pixels[start + 2]) / alpha
        )
        guard saturation >= minSaturation, brightness >= minBrightness else { continue }
        let group = min(Int(hue * CGFloat(hueGroups)), hueGroups - 1)
        let score = saturation * brightness
        weight[group] += score
        hueSum[group] += hue * score
        saturationSum[group] += saturation * score
        colored += 1
    }
    guard Double(colored) >= Double(sampleSize * sampleSize) * minColoredShare,
          let best = weight.indices.max(by: { weight[$0] < weight[$1] })
    else { return nil }
    return UIColor(hue: hueSum[best] / weight[best], saturation: saturationSum[best] / weight[best], brightness: 1, alpha: 1)
}

/// 0 到 1 的红绿蓝换成色相、饱和度、亮度，色相也是 0 到 1
nonisolated private func hsb(red: CGFloat, green: CGFloat, blue: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
    let top = max(red, green, blue)
    let span = top - min(red, green, blue)
    guard span > 0, top > 0 else { return (0, 0, top) }
    let sector = switch top {
    case red: (green - blue) / span
    case green: (blue - red) / span + 2
    default: (red - green) / span + 4
    }
    let hue = sector / 6
    return (hue < 0 ? hue + 1 : hue, span / top, top)
}
