import SwiftUI

/// 编辑器自己的图标，Android 编辑器的矢量图转成的 SVG：画成模板图，颜色跟着字色
enum EditorIcon: String {
    case clear, dateRange, expandMore, formatAlert, formatBold, formatBullets, formatCode, formatDivider, formatFold, formatHeading, formatImage, formatItalic, formatLink, formatMessage, formatNumbers, formatQuote, formatSize, formatStrike, formatTable, lockOpen, lottery, redo, sticker, toolbar, undo, vote
}

extension Image {
    /// 编辑器的图标，默认 24 大小。图标是装饰，读屏不念它的文件名；要说明的由所在的按钮说
    init(editor icon: EditorIcon) {
        self.init(decorative: icon.rawValue, bundle: .module)
    }
}
