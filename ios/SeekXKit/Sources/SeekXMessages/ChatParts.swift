import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

private let bubbleAvatar: CGFloat = 36
private let avatarGap: CGFloat = 8
private let bubbleMaxWidth: CGFloat = 280
private let bubbleRadius: CGFloat = 18
private let bubbleHorizontal: CGFloat = 13
private let bubbleVertical: CGFloat = 9
private let rowPadding: CGFloat = 14
private let rowVertical: CGFloat = 5
private let failedIcon: CGFloat = 20
private let failedSize: CGFloat = 36
private let alertRadius: CGFloat = 14
private let alertIcon: CGFloat = 16
private let closeIcon: CGFloat = 16
private let closeSize: CGFloat = 36
private let fieldRadius: CGFloat = 21
private let fieldMinHeight: CGFloat = 42
private let sendButton: CGFloat = 42
private let inputMaxLines = 5
/// 横着拿手机、窗口矮的时候输入框最多几行
private let shortInputMaxLines = 2

/// 对话占位里的气泡，从下往上：是不是自己发的、气泡多宽
private let bubbleBones: [(mine: Bool, width: CGFloat)] = [(true, 120), (false, 200), (false, 150), (true, 220), (false, 170), (true, 90), (false, 230)]

/// 发送按钮出现和收起：淡入淡出加缩放
private let sendMotion = Animation.easeOut(duration: 0.15)

/// 风险提醒展开收起
private let alertMotion = Animation.easeInOut(duration: 0.2)

/// 一条消息：对方的在左边、浅灰气泡，自己的在右边、主题色气泡，点头像打开这个人；气泡跟着字收窄，最宽 280。
/// outgoing 是我发出去还没在对话里出现的这条现在怎样：正在发时淡一些、下面写"发送中"，没发出去时气泡左边一个红色感叹号、下面写原因，点感叹号调 onFailed
struct MessageBubble: View {
    let message: ChatMessage
    let mine: Bool
    let senderName: String?
    let outgoing: OutgoingState?
    let context: ContentContext
    let onOpenSender: () -> Void
    let onFailed: () -> Void

    var body: some View {
        VStack(alignment: mine ? .trailing : .leading, spacing: 0) {
            HStack(alignment: .top, spacing: avatarGap) {
                if mine {
                    Spacer(minLength: 0)
                    HStack(spacing: 0) {
                        if case .failed = outgoing { FailedMark(action: onFailed) }
                        bubble
                    }
                    sender
                } else {
                    sender
                    bubble
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, rowPadding)
            .padding(.vertical, rowVertical)
            switch outgoing {
            case .sending:
                MetaText("发送中").padding(.trailing, rowPadding + bubbleAvatar + avatarGap)
            case .failed(let reason):
                Text(reason)
                    .textStyle(.bodySmall)
                    .foregroundStyle(Theme.destructive)
                    .padding(.trailing, rowPadding + bubbleAvatar + avatarGap)
            case .sent, nil:
                EmptyView()
            }
        }
        .opacity(outgoing == .sending ? Theme.pendingAlpha : 1)
    }

    private var sender: some View {
        Button(action: onOpenSender) {
            Avatar(uid: message.senderUid, size: bubbleAvatar)
        }
        .buttonStyle(.fade)
        .accessibilityLabel("\(nameOrUid(senderName, message.senderUid))的主页")
    }

    private var bubble: some View {
        WidthLimit(maxWidth: bubbleMaxWidth) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(message.blocks.enumerated()), id: \.offset) { index, block in
                    ContentBlock(block, key: "chat-\(message.id)-\(index)", context: context, trimTop: index == 0, trimBottom: index == message.blocks.count - 1)
                }
            }
            .contentHugsWidth()
            .onAccentColors(mine)
            .padding(.horizontal, bubbleHorizontal)
            .padding(.vertical, bubbleVertical)
            .background(mine ? Theme.primary : Theme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: bubbleRadius))
        }
    }
}

/// 给里面的最多 maxWidth 宽，自己和里面一样大：气泡跟着字收窄，字多时折行
private struct WidthLimit: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(proposal.width ?? maxWidth, maxWidth)
        return subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: proposal.height)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// 没发出去的那条气泡左边的红色感叹号，点了选重发或删除
private struct FailedMark: View {
    let action: () -> Void

    var body: some View {
        PlainIconButton("没发出去，重发或删除", size: failedSize, action: action) {
            Image(icon: .error).sized(failedIcon).foregroundStyle(Theme.destructive)
        }
    }
}

/// 对话中间写的时间，小字居中
struct ChatTime: View {
    let label: String

    var body: some View {
        Text(label)
            .textStyle(.bodySmall)
            .foregroundStyle(Theme.fadedText)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }
}

/// 对话还在取时的占位：几条一左一右、长短不一的气泡，从底部往上排，和真的对话一样
struct ChatBone: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let height = TextStyle.bodyMedium.lineHeight * typeSize.textScale + bubbleVertical * 2
        Skeleton {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ForEach(Array(bubbleBones.reversed().enumerated()), id: \.offset) { _, bone in
                    HStack(alignment: .top, spacing: avatarGap) {
                        if bone.mine { Spacer(minLength: 0) } else { AvatarBone(size: bubbleAvatar) }
                        Bone(RoundedRectangle(cornerRadius: bubbleRadius)).frame(width: bone.width, height: height)
                        if bone.mine { AvatarBone(size: bubbleAvatar) } else { Spacer(minLength: 0) }
                    }
                    .padding(.horizontal, rowPadding)
                    .padding(.vertical, rowVertical)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

/// 对方等级低时的交易风险提醒，浮在消息上面：平常只显示第一句，点一下展开、再点收起；底色半透明，后面的消息模糊着透出来。
/// lines 是网页上的那几句，点叉关掉
struct ChatRiskAlert: View {
    let lines: [String]
    let onDismiss: () -> Void
    @State private var expanded = false

    var body: some View {
        Button {
            withAnimation(alertMotion) { expanded.toggle() }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(icon: .warningFilled).sized(alertIcon).padding(.top, 2)
                VStack(alignment: .leading, spacing: 0) {
                    Text(lines.first ?? "")
                        .textStyle(.bodySmall)
                        .fontWeight(.semibold)
                        .lineLimit(expanded ? nil : 1)
                    if expanded {
                        Text(lines.dropFirst().joined(separator: "\n")).textStyle(.bodySmall)
                    }
                    HStack(spacing: 0) {
                        Text(expanded ? "收起" : "展开").textStyle(.bodySmall)
                        Image(icon: expanded ? .arrowUp : .arrowDown).sized(alertIcon)
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PlainIconButton("关闭提醒", size: closeSize, action: onDismiss) { Image(icon: .close).sized(closeIcon) }
            }
            .foregroundStyle(Theme.onCautionTile)
            .padding(.leading, 12)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: alertRadius)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: alertRadius).fill(Theme.floatingCautionTile))
            }
            .contentShape(RoundedRectangle(cornerRadius: alertRadius))
        }
        .buttonStyle(.plainFade)
        .accessibilityHint(expanded ? "收起" : "展开")
        .padding(.horizontal, rowPadding)
        .padding(.vertical, 8)
    }
}

/// 底部的输入条：一条圆角长条，有字时右边出现发送按钮，还有图片没传完时它不能点，跟着键盘上移；markdown 开着时上方有格式工具。
/// short（横着拿手机）时输入框最多两行，格式工具在顶栏里，这里只写上传进度
struct ChatInput: View {
    @ObservedObject var draft: EditorBuffer
    let tools: EditorTools
    let markdown: Bool
    let short: Bool
    let onSend: () -> Void

    var body: some View {
        let canSend = !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        VStack(spacing: 0) {
            if short {
                ImageUploadStatus(tools: tools)
            } else if markdown {
                MarkdownToolbar(buffer: draft, tools: tools)
            }
            HStack(alignment: .bottom, spacing: 8) {
                MessageField(buffer: draft, placeholder: "发私信…", maxLines: short ? shortInputMaxLines : inputMaxLines)
                    .frame(minHeight: fieldMinHeight)
                    .background(Theme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: fieldRadius))
                if canSend {
                    CircleIconButton(Image(icon: .send), label: "发送", size: sendButton, action: onSend)
                        .disabledWhileUploading(tools)
                        .transition(.opacity.combined(with: .scale))
                }
            }
            .animation(sendMotion, value: canSend)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Theme.surface, ignoresSafeAreaEdges: .bottom)
    }
}
