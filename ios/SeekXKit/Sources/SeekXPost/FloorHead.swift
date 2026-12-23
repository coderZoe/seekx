import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

nonisolated private let nameLineGap: CGFloat = 4
private let floorAvatar: CGFloat = 40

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

/// 楼层头部的占位，和真的头部用同样的排版
struct FloorHeadBone: View {
    var body: some View {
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
