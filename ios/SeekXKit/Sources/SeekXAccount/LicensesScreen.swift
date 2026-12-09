import SeekXUI
import SwiftUI

/// 开源许可页：app 用到的开源代码和图标，每行写它的许可证，点了看原文
public struct LicensesScreen: View {
    private let onBack: () -> Void
    private let onOpen: (String) -> Void
    @State private var scrolled = false

    public init(onBack: @escaping () -> Void, onOpen: @escaping (String) -> Void) {
        self.onBack = onBack
        self.onOpen = onOpen
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("开源许可").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                GroupCard {
                    ForEach(Array(openSource.enumerated()), id: \.element.name) { index, item in
                        if index > 0 { SettingDivider() }
                        ValueRow(item.name, value: item.license, action: { onOpen(item.name) })
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, groupCardGap)
            }
        }
        .background(Theme.groupedBackground)
    }
}

/// 一项的许可证原文：标题是项目名，正文先写项目的版权声明，下面是许可证；name 是开源许可页上的名字
public struct LicenseScreen: View {
    private let name: String
    private let onBack: () -> Void
    @State private var lines: [String]?

    public init(name: String, onBack: @escaping () -> Void) {
        self.name = name
        self.onBack = onBack
    }

    public var body: some View {
        TextPage(title: name, blocks: lines?.map { TextBlock(text: $0) }, onBack: onBack)
            .task {
                guard let item = openSource.first(where: { $0.name == name }) else {
                    lines = []
                    return
                }
                lines = [item.notice].compactMap { $0 } + licenseParagraphs(bundledText(item.file))
            }
    }
}

/// 许可证原文按空行分段，段里折好的行接成一行、去掉开头的缩进；只由 = 或 - 组成的行是标题下的横线和分隔线，在那里分段，不显示
private func licenseParagraphs(_ text: String) -> [String] {
    var result: [String] = []
    var lines: [String] = []
    func endParagraph() {
        if !lines.isEmpty { result.append(lines.joined(separator: " ")) }
        lines = []
    }
    for raw in text.components(separatedBy: "\n") {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.allSatisfy({ $0 == "=" || $0 == "-" }) {
            endParagraph()
        } else {
            lines.append(line)
        }
    }
    endParagraph()
    return result
}
