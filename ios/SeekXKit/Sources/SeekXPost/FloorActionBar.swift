import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 楼层底部按钮的图标大小，点的范围比图标大一圈
private let actionIconSize: CGFloat = 15
private let reactionGap: CGFloat = 3
private let actionPaddingH: CGFloat = 9
private let actionPaddingV: CGFloat = 11
/// 占位里表态按钮的个数，按钮上的数字按两个字宽占位
private let reactionBones = 3
/// 登录着时楼层底部的图标按钮（引用、回复或编辑）的个数，占位里一样多
private let actionBones = 2
private let countBoneChars: CGFloat = 2
/// 表态成功的那一下：图标先放大到 1.6 倍，再用响应 0.16 秒、阻尼 0.5 的弹簧带一点回弹缩回原大小
private let popScale: CGFloat = 1.6
private let popResponse: CGFloat = 0.16
private let popDamping: CGFloat = 0.5
/// 弹一下走完的时间：弹簧的摆动衰减到千分之一
private let popDuration = log(1000) / (popDamping * 2 * .pi / popResponse)

/// 楼层上要登录才能做的操作；没登录时为 nil，楼层底部只显示数
struct FloorActions {
    /// 点赞、投喂鸡腿、反对
    let react: (Comment, Reaction) -> Void
    /// 发出去、站点还没回话的表态
    let sending: SendingReactions
    /// 能不能回复、引用、编辑：照网页，只读帖子里只有管理员能，普通用户的这几个按钮不显示
    let writable: Bool
    /// 这一层是不是现在登录的账号发的，是的话能编辑，不能回复
    let isMine: (Comment) -> Bool
    let quote: (Comment) -> Void
    let reply: (Comment) -> Void
    let edit: (Comment) -> Void
}

/// 楼层底部：左边是回复数，点了展开或收起回复列表；右边是点赞、投喂鸡腿、反对，能写时再加引用和回复（自己的楼层是编辑），没登录时只显示数
struct FloorFoot: View {
    let comment: Comment
    let replyCount: Int
    let expanded: Bool
    let actions: FloorActions?
    let onToggleReplies: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if replyCount > 0 { repliesButton }
            Spacer(minLength: 0)
            if let actions {
                LiveReactions(comment: comment, actions: actions, sending: actions.sending)
            } else {
                ReactionButtons(comment: comment, busy: { _ in false }, onTap: nil)
            }
            if let actions, actions.writable {
                ActionButton(icon: Image(decorative: "quote", bundle: .module), label: "引用") { actions.quote(comment) }
                if actions.isMine(comment) {
                    ActionButton(icon: Image(icon: .edit), label: "编辑") { actions.edit(comment) }
                } else {
                    ActionButton(icon: Image(icon: .reply), label: "回复") { actions.reply(comment) }
                }
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 4)
    }

    private var repliesButton: some View {
        let color = expanded ? Theme.primary : Theme.fadedText
        return Button(action: onToggleReplies) {
            HStack(spacing: 4) {
                Image(icon: .comments).sized(actionIconSize)
                Text(compactCount(replyCount)).textStyle(.labelSmall).lineLimit(1)
                Image(icon: .arrowRight).sized(actionIconSize).rotationEffect(.degrees(expanded ? -90 : 90))
            }
            .foregroundStyle(color)
            .padding(.horizontal, actionPaddingH)
            .padding(.vertical, actionPaddingV)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plainFade)
        .accessibilityLabel("\(replyCount) 条回复")
        .accessibilityHint(expanded ? "收起回复" : "展开回复")
    }
}

/// 登录着时的表态按钮：盯着发出去、站点还没回话的表态
private struct LiveReactions: View {
    let comment: Comment
    let actions: FloorActions
    @ObservedObject var sending: SendingReactions

    var body: some View {
        ReactionButtons(comment: comment, busy: { sending.contains(comment, $0) }) { actions.react(comment, $0) }
    }
}

/// 点赞、投喂鸡腿、反对；onTap 为 nil 时只显示数
private struct ReactionButtons: View {
    let comment: Comment
    let busy: (Reaction) -> Bool
    let onTap: ((Reaction) -> Void)?

    var body: some View {
        ReactionButton(icon: Image(icon: .upvote), label: "点赞", count: comment.upvoteCount, active: comment.upvoted, busy: busy(.upvote), onTap: tap(.upvote))
        ReactionButton(icon: Image(icon: .chicken), label: "投喂鸡腿", count: comment.likeCount, active: comment.liked, busy: busy(.like), onTap: tap(.like))
        ReactionButton(
            icon: Image(decorative: "dislike", bundle: .module),
            label: "反对",
            count: comment.dislikeCount,
            active: comment.disliked,
            busy: busy(.dislike),
            onTap: tap(.dislike)
        )
    }

    private func tap(_ reaction: Reaction) -> (() -> Void)? {
        onTap.map { onTap in { onTap(reaction) } }
    }
}

/// 楼层底部的图标按钮：引用、回复、编辑，和表态按钮一样大
private struct ActionButton: View {
    let icon: Image
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            icon.resizable().scaledToFit().frame(width: actionIconSize, height: actionIconSize)
                .foregroundStyle(Theme.fadedText)
                .padding(.horizontal, actionPaddingH)
                .padding(.vertical, actionPaddingV)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plainFade)
        .accessibilityLabel(label)
    }
}

/// 表态按钮：没表过时是灰色，表过时图标和数字变红，和网页一样，变红的那一下图标弹一下；
/// 发出去、站点还没回话（busy）时图标换成同色的小转圈，点了不起作用。onTap 为 nil 时只显示数
private struct ReactionButton: View {
    let icon: Image
    let label: String
    let count: Int
    let active: Bool
    let busy: Bool
    let onTap: (() -> Void)?
    /// 弹过几次，每多一次图标弹一下
    @State private var pops = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let onTap, !busy {
                Button(action: onTap) { face }
                    .buttonStyle(.plainFade)
            } else {
                face.accessibilityElement(children: .ignore)
            }
        }
        .accessibilityLabel(label)
        .accessibilityValue(String(count))
        .accessibilityAddTraits(active ? .isSelected : [])
        .onChange(of: active) { now in
            if now, !reduceMotion { withAnimation(.linear(duration: popDuration)) { pops += 1 } }
        }
    }

    private var face: some View {
        HStack(spacing: reactionGap) {
            if busy {
                ArcSpinner(size: actionIconSize)
            } else {
                icon.resizable().scaledToFit().frame(width: actionIconSize, height: actionIconSize)
                    .modifier(Pop(count: CGFloat(pops)))
            }
            Text(compactCount(count)).textStyle(.labelSmall).lineLimit(1)
        }
        .foregroundStyle(active ? Theme.reacted : Theme.fadedText)
        .padding(.horizontal, actionPaddingH)
        .padding(.vertical, actionPaddingV)
        .contentShape(Rectangle())
    }
}

/// 表态的图标弹一下：count 每加一，动画在这一段里先一下子放大到 popScale，再照弹簧的公式按时间缩回原大小
private struct Pop: ViewModifier, Animatable {
    var count: CGFloat

    var animatableData: CGFloat {
        get { count }
        set { count = newValue }
    }

    func body(content: Content) -> some View {
        let progress = count - count.rounded(.down)
        return content.scaleEffect(progress > 0 ? 1 + (popScale - 1) * Self.remaining(at: progress * popDuration) : 1)
    }

    /// 弹簧从放大的那一下松开后 t 秒，还剩多少没缩回去（1 是刚松开，0 是缩回原大小，回弹时是负的）
    private static func remaining(at t: CGFloat) -> CGFloat {
        let natural = 2 * .pi / popResponse
        let decay = popDamping * natural
        let swing = natural * (1 - popDamping * popDamping).squareRoot()
        return exp(-decay * t) * (cos(swing * t) + decay / swing * sin(swing * t))
    }
}

/// 楼层底部的占位：右边三个带数字的表态按钮，和真的按钮一样大；数字的宽度跟着系统文字大小放大
struct FloorFootBone: View {
    let withActions: Bool
    @ScaledMetric(relativeTo: .body) private var countWidth = TextStyle.labelSmall.size * countBoneChars

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            ForEach(0..<reactionBones, id: \.self) { _ in
                Bone()
                    .frame(width: actionIconSize + reactionGap + countWidth, height: actionIconSize)
                    .padding(.horizontal, actionPaddingH)
                    .padding(.vertical, actionPaddingV)
            }
            if withActions {
                ForEach(0..<actionBones, id: \.self) { _ in
                    Bone()
                        .frame(width: actionIconSize, height: actionIconSize)
                        .padding(.horizontal, actionPaddingH)
                        .padding(.vertical, actionPaddingV)
                }
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 4)
    }
}
