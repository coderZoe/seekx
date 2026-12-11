import Foundation
import SeekXUI
import SwiftUI

/// 段和段之间的距离
private let paragraphGap: CGFloat = 12

/// 右下角那行小字上面多空的距离
private let footnoteGap: CGFloat = 12

/// 小标题上面多空的距离
private let headingGap: CGFloat = 8

/// 文字页里的一段：heading 为 true 时是加粗的小标题
struct TextBlock {
    let text: String
    var heading = false
}

/// 隐私政策、许可证原文这类文字页（照小红书的"社区规范"）：白底上直接排字，不装进卡片；正文顶上是居中的大标题，footnote 是正文后面靠右的灰色小字（更新时间）。
/// 标题滚出屏幕后顶栏淡入标题，和帖子页一样。段落滚到才排，几千段的长文（Rust 库的许可证）也打开得快。blocks 还没读出来时为 nil
struct TextPage: View {
    let title: String
    let blocks: [TextBlock]?
    var footnote: String?
    let onBack: () -> Void
    @State private var scrolled = false
    @State private var titleHidden = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled) {
                Text(title)
                    .textStyle(.titleLarge)
                    .lineLimit(1)
                    .opacity(titleHidden ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: titleHidden)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                LazyVStack(alignment: .leading, spacing: paragraphGap) {
                    Text(title)
                        .textStyle(.headlineSmall)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: Bool.self, of: { $0.frame(in: .refreshScroll).maxY <= 0 }) { titleHidden = $0 }
                    if let blocks {
                        ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                            if block.heading {
                                Text(block.text).textStyle(.titleMedium).padding(.top, headingGap)
                            } else {
                                Text(block.text).textStyle(.bodyLarge)
                            }
                        }
                        if let footnote {
                            Text(footnote)
                                .textStyle(.bodySmall)
                                .foregroundStyle(Theme.outline)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.top, footnoteGap)
                        }
                    }
                }
                .foregroundStyle(Theme.onSurface)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
                .pageWidth()
                .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.surface)
    }
}

/// 打包在这个模块里名叫 name 的 .txt 文字，读不出来时为空
func bundledText(_ name: String) -> String {
    guard let url = Bundle.module.url(forResource: name, withExtension: "txt") else { return "" }
    return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
}

/// 按空行分段，段里的换行留着，去掉首尾的空白
func paragraphs(_ text: String) -> [String] {
    text.components(separatedBy: "\n")
        .split { $0.trimmingCharacters(in: .whitespaces).isEmpty }
        .map { $0.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
}
