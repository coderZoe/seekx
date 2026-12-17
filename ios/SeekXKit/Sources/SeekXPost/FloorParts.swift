import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

nonisolated private let nameLineGap: CGFloat = 4
private let floorAvatar: CGFloat = 40
private let sectionBand: CGFloat = 8
private let flameSize: CGFloat = 17
private let titleTop: CGFloat = 8
private let titleMetaGap: CGFloat = 10
private let sealSize: CGFloat = 62
private let sealTop: CGFloat = 10
private let sealEnd: CGFloat = 12
private let sealOuterLine: CGFloat = 2
private let sealInnerLine: CGFloat = 1
private let sealRingGap: CGFloat = 3
private let sealTilt: Double = -16
/// 精品帖的标题右边给印章让出的地方，从屏幕右边算
private let sealRoom: CGFloat = 72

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

private let replyPreviewLines = 3
private let cardRadius: CGFloat = 12

/// 标题区：标题，下面是分区、精品只读等级标记和计数；精品帖右上方盖一枚印章
struct PostTitleView: View {
    let info: PostTitleInfo

    var body: some View {
        PostTitleLayout(sealed: info.award) {
            TitleOrBone(title: info.title)
        } meta: {
            if let name = info.categoryName { Tag(name) }
            PostMarks(award: info.award, locked: info.locked, readLimit: info.readLimit)
            if let views = info.views { MetaCount.views(views) }
            if let comments = info.comments { MetaCount.comments(comments) }
            MetaCount.collections(info.collections)
        }
    }
}

/// 标题区的占位：分区和计数还没取到。标题从列表点进来时已经知道，直接显示；点链接进来时还不知道（为 nil），也是灰块
struct PostTitleBone: View {
    let title: String?

    var body: some View {
        PostTitleLayout(sealed: false) {
            TitleOrBone(title: title)
        } meta: {
            TagBone(width: 30)
            TextBone(.bodySmall).frame(width: 40)
            TextBone(.bodySmall).frame(width: 30)
            TextBone(.bodySmall).frame(width: 26)
        }
    }
}

/// 标题区的排版：标题，下面一行分区、标记和计数，放不下时换行；sealed 为 true 时右上方盖一枚精品印章，标题右边给它让出地方
private struct PostTitleLayout<Title: View, Meta: View>: View {
    let sealed: Bool
    @ViewBuilder let title: Title
    @ViewBuilder let meta: Meta

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: titleMetaGap) {
                title
                    .padding(.trailing, sealed ? sealRoom - 16 : 0)
                    .frame(minHeight: sealed ? sealTop + sealSize - titleTop - titleMetaGap : nil, alignment: .topLeading)
                FlowLayout(spacing: 12, lineSpacing: 8) { meta }
            }
            .padding(.horizontal, 16)
            .padding(.top, titleTop)
            .frame(maxWidth: .infinity, alignment: .leading)
            if sealed {
                AwardSeal().padding(.top, sealTop).padding(.trailing, sealEnd)
            }
        }
    }
}

/// 精品帖标题旁的印章：斜着的圆形双线框，里面写"精品"，带一点透明。下面已经有"精品"标签，读屏时跳过它
private struct AwardSeal: View {
    var body: some View {
        ZStack {
            Circle().strokeBorder(Theme.awardSeal, lineWidth: sealOuterLine)
            Circle().strokeBorder(Theme.awardSeal, lineWidth: sealInnerLine).padding(sealOuterLine + sealRingGap)
            Text("精品").textStyle(.seal).foregroundStyle(Theme.awardSeal)
        }
        .frame(width: sealSize, height: sealSize)
        .rotationEffect(.degrees(sealTilt))
        .accessibilityHidden(true)
    }
}

/// 帖子标题，还不知道（为 nil）时是两行灰块，第二行一半长
private struct TitleOrBone: View {
    let title: String?

    var body: some View {
        if let title {
            Text(title).textStyle(.headlineSmall)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                TextBone(.headlineSmall)
                PartialWidth(share: 0.5) { TextBone(.headlineSmall) }
            }
        }
    }
}

/// 热门回复的小标题：火焰图标加文字，都用热门的颜色
struct HotTitle: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(decorative: "flame", bundle: .module).resizable().scaledToFit().frame(width: flameSize, height: flameSize)
            Text("热门回复").textStyle(.titleMedium)
        }
        .foregroundStyle(Theme.tangerineAccent)
        .sectionTitlePadding()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 楼层列表上面的小标题，上面一道色带和前面隔开，后面跟回复数（不知道时不写）
struct AllTitle: View {
    let text: String
    let count: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.sectionBand).frame(height: sectionBand)
            HStack(spacing: 6) {
                Text(text).textStyle(.titleMedium)
                if let count {
                    Text(verbatim: "\(count)").textStyle(.bodySmall).foregroundStyle(Theme.outline)
                }
            }
            .sectionTitlePadding()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

extension View {
    fileprivate func sectionTitlePadding() -> some View {
        padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 等级查到时淡入，后面的标签跟着让开
private let levelFade = Animation.easeOut(duration: 0.2)

/// 楼层头部：左边是头像、作者、等级、标签、时间，右边是回复标签和楼层号；hot 为 true 时名字后面加"热门"标签。
/// level 是作者的等级，不显示等级或者还没查到时为 nil
struct FloorHead: View {
    let comment: Comment
    let context: ContentContext
    let hot: Bool
    let level: Int?

    var body: some View {
        let user = comment.author.user
        FloorHeadLayout {
            UserButton(uid: user.uid, name: user.name, open: context.openUser) {
                Avatar(uid: user.uid, size: floorAvatar)
                    .overlay(Circle().strokeBorder(Theme.outlineVariant, lineWidth: 1))
            }
        } name: {
            NameLine {
                UserButton(uid: user.uid, name: user.name, shape: .text, open: context.openUser) {
                    Text(nameOrUid(user.name, user.uid))
                        .textStyle(.titleSmall)
                        .foregroundStyle(Theme.onSurface)
                        .lineLimit(1)
                }
                if let level {
                    LevelTag(level: level, size: .compact, solid: true)
                        .layoutValue(key: NameLinePartKey.self, value: .level)
                        .transition(.opacity)
                }
                if comment.author.isOp || !comment.author.roles.isEmpty || comment.pinned || hot {
                    HorizontalScroll {
                        HStack(spacing: nameLineGap) {
                            if comment.author.isOp {
                                Tag("楼主", color: Theme.onPrimaryContainer, background: Theme.primaryContainer, size: .compact)
                            }
                            if comment.pinned {
                                Tag("置顶", color: Theme.onTertiaryContainer, background: Theme.tertiaryContainer, size: .compact)
                            }
                            if hot {
                                Tag("热门", color: Theme.tangerineAccent, background: Theme.accentTile(Theme.tangerineAccent), size: .compact)
                            }
                            RoleMarks(comment.author.roles, size: .compact)
                        }
                    }
                    .layoutValue(key: NameLinePartKey.self, value: .tags)
                }
            }
            .animation(levelFade, value: level)
        } meta: {
            MetaText([relativeTime(comment.createdAt), comment.editedAt == nil ? nil : "已编辑"].compactMap { $0 }.joined(separator: " · "))
        } trailing: {
            let targets = comment.body.replyTargets
            if !targets.isEmpty {
                ReplyTag(targets.map { ReplyTo(uid: context.uids[$0.name], floor: $0.floor) }, onOpen: context.openFloor)
                    .padding(.leading, 8)
            }
        } floor: {
            Text(verbatim: "#\(comment.floor)").textStyle(.labelSmall).foregroundStyle(Theme.fadedText).lineLimit(1)
        }
    }
}

/// 一层楼的占位：头部、几行正文、底部按钮，和真的楼层用同样的排版，下面是分隔线。lines 是每行正文的长度占一行的几成，
/// withActions 是登录着、楼层底部还有引用和回复两个按钮
struct FloorBone: View {
    let lines: [CGFloat]
    let withActions: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content.padding(.horizontal, 16)
            FloorDivider()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            FloorHeadLayout {
                AvatarBone(size: floorAvatar)
            } name: {
                TextBone(.titleSmall).frame(width: 72)
            } meta: {
                TextBone(.bodySmall).frame(width: 96)
            } trailing: {
                EmptyView()
            } floor: {
                TextBone(.labelSmall).frame(width: 20)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { _, share in
                PartialWidth(share: share) { TextBone(.bodyMedium) }
            }
            FloorFootBone(withActions: withActions)
        }
    }
}

/// 占满给的宽度，里面的东西只占 share 那么宽、靠左：占位的灰条长短不一，像一行行的字
private struct PartialWidth: Layout {
    let share: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 0
        let height = subviews.first?.sizeThatFits(ProposedViewSize(width: width * share, height: nil)).height ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width * share, height: bounds.height))
    }
}

/// 名字那一行里的一格是什么，没标的是名字
nonisolated private enum NameLinePart {
    case name, level, tags
}

nonisolated private struct NameLinePartKey: LayoutValueKey {
    static let defaultValue = NameLinePart.name
}

/// 楼层头部名字那一行：名字、等级固定，后面其余的标签排在一排里左右滑，名字只有自己都放不下时才截短，整行不超出给它的宽度
private struct NameLine<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        NameLineLayout { content }
            .clipped()
    }
}

private struct NameLineLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(proposal, subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(ProposedViewSize(width: bounds.width, height: nil), subviews)
        let height = frames.map(\.height).max() ?? 0
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + (height - frame.height) / 2),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    /// 名字按完整的宽度放，放不下才截短；等级照它自己的宽度跟在名字后面；后面的标签分剩下的地方。和 subviews 一一对应
    private func arrange(_ proposal: ProposedViewSize, _ subviews: Subviews) -> [CGRect] {
        let parts = subviews.map { $0[NameLinePartKey.self] }
        guard let nameIndex = parts.firstIndex(of: .name) else { return [] }
        let levelIndex = parts.firstIndex(of: .level)
        let tagsIndex = parts.firstIndex(of: .tags)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let levelSize = levelIndex.map { subviews[$0].sizeThatFits(.unspecified) } ?? .zero
        let gaps = nameLineGap * CGFloat([levelIndex, tagsIndex].compactMap { $0 }.count)
        let nameWanted = subviews[nameIndex].sizeThatFits(.unspecified)
        let tagsWanted = tagsIndex.map { subviews[$0].sizeThatFits(.unspecified) } ?? .zero
        let room = width.map { max($0 - levelSize.width - gaps, 0) } ?? nameWanted.width + tagsWanted.width
        let nameWidth = min(nameWanted.width, room)
        let nameSize = subviews[nameIndex].sizeThatFits(ProposedViewSize(width: nameWidth, height: nil))
        var frames = Array(repeating: CGRect.zero, count: subviews.count)
        frames[nameIndex] = CGRect(x: 0, y: 0, width: nameWidth, height: nameSize.height)
        var x = nameWidth
        if let levelIndex {
            x += nameLineGap
            frames[levelIndex] = CGRect(x: x, y: 0, width: levelSize.width, height: levelSize.height)
            x += levelSize.width
        }
        if let tagsIndex {
            x += nameLineGap
            let tagsWidth = max(min(tagsWanted.width, room - nameWidth), 0)
            frames[tagsIndex] = CGRect(x: x, y: 0, width: tagsWidth, height: tagsWanted.height)
        }
        return frames
    }
}

/// 楼层头部的排版：头像，右边上下两行，再往右是 trailing 和楼层号。真的楼层和占位共用
private struct FloorHeadLayout<Avatar: View, Name: View, Meta: View, Trailing: View, Floor: View>: View {
    @ViewBuilder let avatar: Avatar
    @ViewBuilder let name: Name
    @ViewBuilder let meta: Meta
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let floor: Floor

    var body: some View {
        HStack(spacing: 0) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                name
                meta
            }
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing.layoutPriority(1)
            floor.fixedSize().padding(.leading, 10).layoutPriority(1)
        }
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}

/// 楼层之间的分隔线，贯穿整个屏幕
struct FloorDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 0.5)
    }
}

/// 折着的楼层写什么：不写名字，屏蔽本来就是不想看到这个人
private func foldedText(_ floor: Int) -> String { "已屏蔽的回复 · #\(floor)" }

/// 屏蔽的人的楼层选了折叠时代替整层的一行：左边"已屏蔽的回复 · #N"，右边"点开看"或"收起"，整行能点
struct FoldedFloor: View {
    let floor: Int
    let open: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                Image(icon: .block).sized(18).foregroundStyle(Theme.outline)
                Text(foldedText(floor))
                    .textStyle(.bodyMedium)
                    .foregroundStyle(Theme.outline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(open ? "收起" : "点开看").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
                Image(icon: .arrowRight)
                    .sized(20)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .rotationEffect(.degrees(open ? -90 : 90))
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
    }
}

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
private struct FloorFootBone: View {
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

/// 展开的回复列表，点一条跳到那层；hasMoreAfter 时后面的页里可能还有，onFindMore 往后取
struct ReplyList: View {
    let entries: [ReplyEntry]
    let folded: Set<Int>
    let hasMoreAfter: Bool
    let context: ContentContext
    let onFindMore: () -> Void
    let onCollapse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5).fill(Theme.primary).frame(width: 3, height: 14)
                Text(verbatim: "\(entries.count) 条回复").textStyle(.labelLarge)
            }
            ForEach(entries, id: \.comment.floor) { entry in
                let floor = entry.comment.floor
                if folded.contains(floor) {
                    FoldedReplyCard(floor: floor) { context.openFloor(floor) }
                } else {
                    ReplyCard(entry: entry, context: context) { context.openFloor(floor) }
                }
            }
            if hasMoreAfter {
                PlainTextButton("后面的页里可能还有回复，继续查找", action: onFindMore).frame(maxWidth: .infinity)
            }
            PlainTextButton("收起回复", action: onCollapse).frame(maxWidth: .infinity)
        }
        .padding(.bottom, 8)
    }
}

private struct ReplyCard: View {
    let entry: ReplyEntry
    let context: ContentContext
    let onOpen: () -> Void

    var body: some View {
        let user = entry.comment.author.user
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: 10) {
                UserButton(uid: user.uid, name: user.name, open: context.openUser) {
                    Avatar(uid: user.uid, size: 28)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Text(nameOrUid(user.name, user.uid)).textStyle(.labelLarge).lineLimit(1)
                            MetaText(entry.kind == .quote ? "引用了这层" : "回复了这层").fixedSize()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        MetaText("#\(entry.comment.floor)").fixedSize()
                    }
                    if !entry.preview.isEmpty {
                        RichText(entry.preview, style: .compactBody, context: context, maxLines: replyPreviewLines, selectable: false)
                            .environment(\.contentTextColor, Theme.onSurfaceVariant)
                    }
                    if !entry.alsoFloors.isEmpty {
                        MetaText("同时回复了 " + entry.alsoFloors.map { "#\($0)" }.joined(separator: "、"))
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .replyCardBox()
    }
}

/// 楼层下面回复列表里屏蔽的人的那一条：和别的回复一样的小卡，只写"已屏蔽的回复 · #N"，点了跳到那一层
private struct FoldedReplyCard: View {
    let floor: Int
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                Image(icon: .block).sized(16).foregroundStyle(Theme.outline)
                Text(foldedText(floor)).textStyle(.bodyMedium).foregroundStyle(Theme.outline)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .replyCardBox()
    }
}

extension View {
    /// 回复小卡的外观：浅色的底、细边、圆角
    fileprivate func replyCardBox() -> some View {
        background(Theme.softFill)
            .clipShape(RoundedRectangle(cornerRadius: cardRadius))
            .overlay(RoundedRectangle(cornerRadius: cardRadius).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}
