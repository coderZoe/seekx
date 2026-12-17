import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let avatarSize: CGFloat = 44
private let rowPadding: CGFloat = 16
private let avatarGap: CGFloat = 12
/// 分隔线从文字开头画起
private let textStart = rowPadding + avatarSize + avatarGap

/// 通知列表还在取时画几行占位，内容还没取到时那一行占多宽
private let noticeBones = 8
private let excerptBone: CGFloat = 0.6
private let excerptBar: CGFloat = 3
private let pillIcon: CGFloat = 15
private let excerptLines = 2
private let wordsLines = 4

/// 楼层内容取的时候出错了，再滑动或下次打开这个列表时会重新取
private let notLoaded = "内容没取到"

/// 评论通知下面回复、赞两枚胶囊之间的空
private let pillGap: CGFloat = 10

/// 一条通知的内容和点开后去的地方
struct NoticeRowView: View {
    let notice: Notice
    let contents: FloorContents
    let upvoted: Set<Int>
    let upvoting: Set<Int>
    let context: ContentContext
    let onOpenPost: (_ postId: Int, _ title: String?, _ floor: Int?) -> Void
    let onReply: (CommentNotice) -> Void
    let onUpvote: (CommentNotice) -> Void

    var body: some View {
        switch notice {
        case .comment(let comment):
            CommentRow(
                notice: comment,
                contents: contents,
                upvoted: upvoted.contains(comment.commentId),
                upvoting: upvoting.contains(comment.commentId),
                context: context,
                onOpenPost: onOpenPost,
                onReply: onReply,
                onUpvote: onUpvote
            )
        case .system(let system):
            switch system.kind {
            case .commentReacted(let user, let reaction, let floor):
                let content = contents[floor]
                let title = content.snippet?.title
                NoticeFrame(user: user, openUser: context.openUser, action: reaction.onComment, time: system.time) {
                    onOpenPost(floor.postId, title, floor.floor)
                } content: {
                    Excerpt(content: content, context: context)
                    PostTitle(title: title)
                }
            case .postReacted(let user, let reaction, let postId, let title):
                NoticeFrame(user: user, openUser: context.openUser, action: reaction.onPost, time: system.time) {
                    onOpenPost(postId, title, nil)
                } content: {
                    PostTitle(title: title)
                }
            case .newPost(let user, let postId):
                let content = contents[FloorRef(postId: postId, floor: 0)]
                NoticeFrame(user: user, openUser: context.openUser, action: newPostLabel, time: system.time) {
                    onOpenPost(postId, content.snippet?.title, nil)
                } content: {
                    switch content {
                    case .loading: Placeholder()
                    case .gone: MetaText("这个帖子已经看不到了")
                    case .failed: MetaText(notLoaded)
                    case .ready(let snippet): PostTitle(title: snippet.title)
                    }
                }
            case .other(let blocks):
                SystemRow(time: system.time, blocks: blocks, key: "notice-\(system.id)", context: context)
            }
        }
    }
}

/// 小红书式的一行：头像、名字、做了什么和时间，下面是内容；点头像和名字打开这个人，点别处打开通知说的帖子
private struct NoticeFrame<Content: View>: View {
    let user: SiteUser
    let openUser: OpenUser?
    let action: String
    let time: Date?
    let onOpen: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: onOpen) {
            NoticeLayout {
                UserButton(uid: user.uid, name: user.name, open: openUser) {
                    Avatar(uid: user.uid, size: avatarSize)
                }
            } name: {
                UserButton(uid: user.uid, name: user.name, shape: .text, open: openUser) {
                    Text(nameOrUid(user.name, user.uid))
                        .textStyle(.titleSmall)
                        .foregroundStyle(Theme.onSurface)
                        .lineLimit(1)
                }
            } action: {
                Text(verbatim: "\(action)  \(relativeTime(time))")
                    .textStyle(.bodySmall)
                    .foregroundStyle(Theme.onSurfaceVariant)
            } content: {
                content
            }
        }
        .buttonStyle(.highlight)
    }
}

/// 一行通知的排版：左边头像，右边名字、做了什么和时间，下面是内容，底下一条从文字开头画起的细线
private struct NoticeLayout<Leading: View, Name: View, Action: View, Content: View>: View {
    @ViewBuilder let avatar: Leading
    @ViewBuilder let name: Name
    @ViewBuilder let action: Action
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: avatarGap) {
            avatar
            VStack(alignment: .leading, spacing: 6) {
                name
                action
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, rowPadding)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, textStart)
        }
    }
}

/// 通知列表还在取时的占位：几行和真的通知一样的排版
struct NoticeListBone: View {
    var body: some View {
        Skeleton {
            VStack(spacing: 0) {
                ForEach(0..<noticeBones, id: \.self) { _ in
                    NoticeLayout {
                        AvatarBone(size: avatarSize)
                    } name: {
                        TextBone(.titleSmall).frame(width: 80)
                    } action: {
                        TextBone(.bodySmall).frame(width: 110)
                    } content: {
                        TextBone(.bodyMedium).widthFraction(excerptBone)
                    }
                }
            }
        }
    }
}

/// 评论、回复、引用和 @我：这层的话，回复或引用了我时下面是我的原话，再下面是帖子标题、回复和点赞
private struct CommentRow: View {
    let notice: CommentNotice
    let contents: FloorContents
    let upvoted: Bool
    let upvoting: Bool
    let context: ContentContext
    let onOpenPost: (_ postId: Int, _ title: String?, _ floor: Int?) -> Void
    let onReply: (CommentNotice) -> Void
    let onUpvote: (CommentNotice) -> Void

    var body: some View {
        let content = contents[notice.floor]
        NoticeFrame(user: notice.user, openUser: context.openUser, action: contents.relation(notice).label, time: notice.time) {
            onOpenPost(notice.floor.postId, notice.title, notice.floor.floor)
        } content: {
            switch content {
            case .loading: Placeholder()
            case .gone: MetaText("这条评论已经看不到了")
            case .failed: MetaText(notLoaded)
            case .ready(let snippet):
                if !snippet.inlines.isEmpty {
                    RichText(snippet.inlines, style: .bodyMedium, context: context, maxLines: wordsLines, selectable: false)
                }
            }
            if let original = contents.original(notice) {
                Excerpt(content: original, context: context)
            }
            PostTitle(title: notice.title)
            HStack(spacing: pillGap) {
                ActionPill(icon: .reply, label: "回复", active: false) { onReply(notice) }
                ActionPill(icon: .upvote, label: "赞", active: upvoted, busy: upvoting) { onUpvote(notice) }
            }
            .padding(.top, 2)
        }
    }
}

/// 系统通知原样显示，链接可以点
private struct SystemRow: View {
    let time: Date?
    let blocks: [Block]
    let key: String
    let context: ContentContext

    var body: some View {
        HStack(alignment: .top, spacing: avatarGap) {
            Avatar(uid: NodeSeek.systemUid, size: avatarSize)
            VStack(alignment: .leading, spacing: 0) {
                MetaText(relativeTime(time))
                ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                    ContentBlock(block, key: "\(key)-\(index)", context: context, trimTop: index == 0, trimBottom: index == blocks.count - 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, rowPadding)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, textStart)
        }
    }
}

/// 引用出来的一段话，左边一道竖线。还没取到时显示占位，看不到了或没取到时说明一下
private struct Excerpt: View {
    let content: FloorContent
    let context: ContentContext

    var body: some View {
        Group {
            switch content {
            case .loading: Placeholder()
            case .gone: MetaText("内容已经看不到了")
            case .failed: MetaText(notLoaded)
            case .ready(let snippet):
                RichText(snippet.inlines, style: .bodyMedium, context: context, maxLines: excerptLines, selectable: false)
                    .environment(\.contentTextColor, Theme.onSurfaceVariant)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, excerptBar + 8)
        .overlay(alignment: .leading) {
            Capsule().fill(Theme.outlineVariant).frame(width: excerptBar)
        }
    }
}

/// 通知出自哪个帖子，没有标题时不显示
private struct PostTitle: View {
    let title: String?

    var body: some View {
        if let title, !title.isEmpty { PostTitleLabel(title) }
    }
}

/// 内容还在取的时候占位，和一行摘录一样高
private struct Placeholder: View {
    var body: some View {
        Skeleton { TextBone(.bodyMedium).widthFraction(excerptBone) }
    }
}

/// 评论下面的小胶囊按钮：图标和字，active 时是表态过的红色；发出去、站点还没回话（busy）时图标换成同色的小转圈，点了不起作用
private struct ActionPill: View {
    let icon: Icon
    let label: String
    let active: Bool
    var busy = false
    let action: () -> Void

    var body: some View {
        let color = active ? Theme.reacted : Theme.onSurfaceVariant
        Button(action: action) {
            HStack(spacing: 4) {
                if busy { ArcSpinner(size: pillIcon) } else { Image(icon: icon).sized(pillIcon) }
                Text(label).textStyle(.labelMedium)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.surfaceContainerHigh, in: Capsule())
        }
        .buttonStyle(.fade)
        .disabled(busy)
        .minimumTapTarget()
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
