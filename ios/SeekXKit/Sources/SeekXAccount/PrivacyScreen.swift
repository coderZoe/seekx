import SeekXUI
import SwiftUI

/// 条文里以它开头的一段是小标题
private let headingMark = "## "

/// 隐私政策：条文在包里的 privacy_policy.txt，空行分段，"## " 开头的一段是小标题，最后一段是更新日期，排在正文后面靠右
public struct PrivacyScreen: View {
    private let onBack: () -> Void
    @State private var lines: [String]?

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        let blocks = lines?.dropLast().map { line in
            line.hasPrefix(headingMark) ? TextBlock(text: String(line.dropFirst(headingMark.count)), heading: true) : TextBlock(text: line)
        }
        TextPage(title: "隐私政策", blocks: blocks, footnote: lines?.last, onBack: onBack)
            .task { lines = paragraphs(bundledText("privacy_policy")) }
    }
}
