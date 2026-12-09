import SwiftUI
import UIKit

/// app 的图标，和 Android 同一套（Android 的矢量图和用到的 Material Icons 转成的 SVG）：画成模板图，颜色跟着字色
public enum Icon: String, CaseIterable, Sendable {
    case alertCaution, alertImportant, alertNote, alertTip, alertWarning
    /// 返回：细线的向左折角，照苹果和微信的返回
    case back
    case block, chicken, comments, copy, diamond, disclosure, edit, error, image, lock, moreHoriz, openInNew, post, reply, star, stardust, textFields, upvote, views, visibility, visibilityOff
    case add, check, checkCircle, close, dateRange, delete, dropDown, menu, search, arrowLeft, arrowRight, arrowUp, arrowDown, person, personFilled, share, warning, warningFilled
    case email, notifications, send
    /// 自己主页顶栏上的编辑资料、分享：Material Symbols Rounded，线条粗细 350
    case barEdit, barShare
}

extension Image {
    /// app 自己的图标，默认 24 大小。图标是装饰，读屏不念它的文件名；要说明的由所在的按钮或旁边的字说
    public init(icon: Icon) {
        self.init(decorative: icon.rawValue, bundle: .module)
    }

    /// 图标缩放到 size 见方
    public func sized(_ size: CGFloat) -> some View {
        resizable().scaledToFit().frame(width: size, height: size)
    }
}

/// 嵌在字里的图标往下挪多少个字高：汉字比字的基线低一点，挪下去后和汉字上下居中
private let inlineIconDrop: CGFloat = 0.1

extension Text {
    /// 嵌在一段字里的 app 图标，和字一样高（size 是字号），颜色跟着字，和汉字上下居中
    public init(icon: Icon, size: CGFloat) {
        let side = CGSize(width: size, height: size)
        let drawn = UIImage(named: icon.rawValue, in: .module, compatibleWith: nil).map { source in
            UIGraphicsImageRenderer(size: side).image { _ in source.draw(in: CGRect(origin: .zero, size: side)) }
        }
        let image = drawn.map { Image(uiImage: $0.withRenderingMode(.alwaysTemplate)) } ?? Image(icon: icon)
        self = Text(image).baselineOffset(-size * inlineIconDrop)
    }
}
