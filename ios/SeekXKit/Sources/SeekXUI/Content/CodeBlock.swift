import SeekXCore
import SwiftUI

/// 代码块上方复制按钮的大小，点的范围往外多出 `copyTapOutset`
private let copyButtonSize: CGFloat = 32
private let copyTapOutset: CGFloat = 8

/// 代码块：上面是语言和复制按钮，代码左右滑，站点标出来的词照网页上色；终端输出深底浅字，照控制符给的颜色
struct CodeBlockView: View {
    let code: CodeBlock
    let toasts: ToastState

    var body: some View {
        let terminal = code.terminal
        let textColor = terminal ? Theme.terminalText : Theme.onSurface
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(terminal ? "终端输出" : code.language ?? "代码")
                    .textStyle(.labelSmall)
                    .foregroundStyle(Theme.faded(textColor))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { Clipboard.copy(code.runs.map(\.text).joined(), toasts: toasts) } label: {
                    Image(icon: .copy)
                        .sized(16)
                        .foregroundStyle(Theme.faded(textColor))
                        .frame(width: copyButtonSize, height: copyButtonSize)
                        .contentShape(Rectangle().inset(by: -copyTapOutset))
                }
                .buttonStyle(.plainFade)
                .accessibilityLabel("复制代码")
            }
            .padding(.leading, 12)
            .padding(.trailing, 4)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            ScrollView(.horizontal) {
                Text(styled)
                    .textStyle(.code)
                    .foregroundStyle(textColor)
                    .fixedSize()
                    .padding(12)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(terminal ? Theme.terminalBackground : Theme.fill)
        .clipShape(RoundedRectangle(cornerRadius: boxRadius))
        .overlay(RoundedRectangle(cornerRadius: boxRadius).strokeBorder(Theme.hairline, lineWidth: 1))
    }

    /// 代码文字的样子：终端输出用控制符给的颜色，别的代码里站点标出来的词用网页的配色
    private var styled: AttributedString {
        var text = AttributedString()
        for run in code.runs {
            var part = AttributedString(run.text)
            if let token = run.token {
                part.foregroundColor = Theme.codeToken(token).color
            } else if let rgb = run.rgb {
                part.foregroundColor = Color(uiColor: UIColor(rgb: UInt32(truncatingIfNeeded: rgb)))
            }
            if let background = run.background { part.backgroundColor = Color(uiColor: UIColor(rgb: UInt32(truncatingIfNeeded: background))) }
            var intent = InlinePresentationIntent()
            if run.bold { intent.insert(.stronglyEmphasized) }
            if run.italic { intent.insert(.emphasized) }
            if !intent.isEmpty { part.inlinePresentationIntent = intent }
            if run.underline { part.underlineStyle = .single }
            text += part
        }
        return text
    }
}
