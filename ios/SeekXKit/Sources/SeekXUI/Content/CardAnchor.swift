import SwiftUI
import UIKit

/// 名字这类文字做锚点时轮廓的圆角
private let textAnchorRadius: CGFloat = 4

/// 打开一个人：uid 不知道时为 nil，name 不知道时为 nil；anchor 是被点的那一块，用户卡片挨着它弹出
public typealias OpenUser = (_ uid: Int?, _ name: String?, _ anchor: CardAnchor?) -> Void

/// 做锚点的那一块是什么形状：头像是圆，名字这类文字是贴着字的圆角框
public enum AnchorShape: Sendable {
    case circle, text
}

/// 用户卡片挨着放的那一块在窗口里的范围和轮廓：卡片放在它上面、放不下就放下面，遮罩在轮廓那里留空
public struct CardAnchor {
    public let bounds: CGRect
    public let outline: Path

    /// frame 这一块，按 shape 的轮廓
    init(frame: CGRect, shape: AnchorShape) {
        bounds = frame
        outline = switch shape {
        case .circle: Path(ellipseIn: frame)
        case .text: Path(roundedRect: frame, cornerRadius: textAnchorRadius)
        }
    }

    /// 一段文字，换了行时每一行一个圆角框；lines 为空时为 nil
    init?(lines: [CGRect]) {
        guard !lines.isEmpty else { return nil }
        var path = Path()
        for line in lines {
            path.addRoundedRect(in: line, cornerSize: CGSize(width: textAnchorRadius, height: textAnchorRadius))
        }
        outline = path
        bounds = path.boundingRect
    }
}

extension UITextView {
    /// range 这段字做锚点：每一行占的范围换到窗口里。文字框用 TextKit 2 排字
    func cardAnchor(for range: NSRange) -> CardAnchor? {
        guard let layout = textLayoutManager, let content = layout.textContentManager,
              let start = content.location(content.documentRange.location, offsetBy: range.location),
              let end = content.location(start, offsetBy: range.length),
              let textRange = NSTextRange(location: start, end: end)
        else { return nil }
        var lines: [CGRect] = []
        layout.enumerateTextSegments(in: textRange, type: .standard, options: []) { _, frame, _, _ in
            lines.append(frame)
            return true
        }
        let inset = textContainerInset
        return CardAnchor(lines: lines.map { convert($0.offsetBy(dx: inset.left, dy: inset.top), to: nil) })
    }
}
