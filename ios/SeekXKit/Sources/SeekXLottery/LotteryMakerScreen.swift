import SeekXCore
import SeekXEditor
import SeekXUI
import SwiftUI

/// 幸运抽奖：照网页的抽奖页生成开奖链接，表单和编辑器里插入抽奖的一样；生成后一张结果卡，能复制链接、复制为markdown
public struct LotteryMakerScreen: View {
    private let onBack: () -> Void
    @State private var form = LotteryForm(postId: nil)
    @State private var draw: LotteryDraw?
    @State private var toasts = ToastState()
    @State private var scrolled = false

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("幸运抽奖").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                VStack(alignment: .leading, spacing: 8) {
                    LotteryFields(form: form)
                    CapsuleButton("生成链接", size: .large, look: .solid, fills: true) { draw = form.generate() }
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .pageWidth()
                .frame(maxWidth: .infinity)
                if let draw {
                    GeneratedLink(draw: draw, toasts: toasts)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
    }
}

/// 生成的开奖链接：一张卡，上面是链接，下面左边复制链接、右边复制为markdown，中间一道细线
private struct GeneratedLink: View {
    let draw: LotteryDraw
    let toasts: ToastState

    var body: some View {
        let link = NodeSeek.lotteryLink(draw)
        GroupCard {
            Text("开奖链接")
                .textStyle(.bodySmall)
                .foregroundStyle(Theme.onSurfaceVariant)
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 4)
            Text(verbatim: link)
                .textStyle(.bodySmall)
                .monospaced()
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: 0) {
                CopyAction(text: "复制链接") { Clipboard.copy(link, toasts: toasts) }
                Rectangle().fill(Theme.hairline).frame(width: 1)
                CopyAction(text: "复制为markdown") { Clipboard.copy(NodeSeek.lotterySnippet(draw), toasts: toasts) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 结果卡下面的一个按钮：主色的字，整块能点
private struct CopyAction: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .textStyle(.labelLarge)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.primary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }
}
