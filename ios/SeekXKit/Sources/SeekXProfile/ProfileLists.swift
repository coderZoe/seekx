import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let cardRadius: CGFloat = 16
private let cardGap: CGFloat = 12
private let commentLines = 4

/// 第一次加载时画的占位卡片数，屏幕放不下的会被列表略过
private let boneCards = 8

/// 占位里第二行的长度
private let titleTail: CGFloat = 0.56

/// 评论占位上，出自哪个帖子那一行右边空出的长度
private let commentSourceGap: CGFloat = 80

/// 说明页占位每行的长度
private let readmeBones: [CGFloat] = [1, 1, 0.7, 0.86, 0.4]

/// 没写个人说明页时的提示，和网页一样
private let noReadme = "没有找到readme 🙄"

/// 主页下面圆角区域里（说明、主题帖、评论）内容两边的留白，比帖子楼层松一点
let sheetSide: CGFloat = 20

/// 单独一页的列表（收藏）两边的留白
private let pageSide: CGFloat = 16

/// 主题帖和收藏：一张卡片一个帖子，标题有阅读权限时后面跟一把锁，看过的（marked）标题淡一些，点开进入帖子；inSheet 为 true 时放在主页下面的圆角区域里
struct MemberPostList: View {
    let list: PagedList<MemberPost, Int>
    let emptyText: String
    let marked: Records<Int, Visit>
    var inSheet = false
    let onOpen: (MemberPost) -> Void

    var body: some View {
        PagedCards(list: list, emptyText: emptyText, side: inSheet ? sheetSide : pageSide) {
            PostBone()
        } card: { post in
            CardButton { onOpen(post) } content: {
                HStack(spacing: 8) {
                    Text(post.title)
                        .textStyle(.titleMedium)
                        .fontWeight(.medium)
                        .foregroundStyle(marked.contains(post.postId) ? Theme.visitedTitle : Theme.onSurface)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let readLimit = post.readLimit {
                        ReadLimitTag(readLimit).fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
        }
    }
}

/// 评论：每条一张卡片，上面一行是出自哪个帖子和楼层号，主楼写"主楼"，下面是评论文字，站点没给文字时照网页写 [no text]。点开跳到那一层
struct CommentList: View {
    let list: PagedList<MemberComment, Int>
    let onOpen: (MemberComment) -> Void

    var body: some View {
        PagedCards(list: list, emptyText: "还没有评论", side: sheetSide) {
            CommentBone()
        } card: { comment in
            CardButton { onOpen(comment) } content: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        PostTitleLabel(comment.title, readLimit: comment.readLimit)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: comment.floor == 0 ? "主楼" : "#\(comment.floor)")
                            .textStyle(.labelSmall)
                            .foregroundStyle(Theme.onSurfaceVariant)
                    }
                    Group {
                        if comment.text.isEmpty {
                            Text(verbatim: "[no text]").foregroundStyle(Theme.onSurfaceVariant)
                        } else {
                            Text(comment.text).foregroundStyle(Theme.onSurface).lineLimit(commentLines)
                        }
                    }
                    .textStyle(.bodyMedium)
                    .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
        }
    }
}

/// 个人说明页，按站点的 Markdown 规则分好的块（blocks）显示，没写时照网页写一句；还在等用户信息时画占位，没取到时什么都不画（原因写在头部）
struct ReadmeView: View {
    let lookup: MemberLookup
    let blocks: [Block]
    let context: ContentContext

    var body: some View {
        Group {
            switch lookup {
            case .waiting:
                Skeleton {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(readmeBones.enumerated()), id: \.offset) { _, share in
                            TextBone(.bodyMedium).widthFraction(share)
                        }
                    }
                }
            case .found:
                Readme(blocks: blocks, context: context)
            case .notFound, .failed:
                EmptyView()
            }
        }
        .padding(.horizontal, sheetSide)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }
}

/// 写了的说明一块块排下来，没写时写 `noReadme`
private struct Readme: View {
    let blocks: [Block]
    let context: ContentContext

    var body: some View {
        if blocks.isEmpty {
            Text(noReadme)
                .textStyle(.bodyMedium)
                .foregroundStyle(Theme.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
        } else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                    ContentBlock(block, key: "readme-\(index)", context: context, trimTop: index == 0, trimBottom: index == blocks.count - 1)
                }
            }
        }
    }
}

/// 一页页往下取的卡片列表：第 1 页没到时画占位，没有内容时显示提示，有内容时一张张排下来，最后是加载中、出错或到底了
private struct PagedCards<Item, Key, Bone: View, Card: View>: View {
    @ObservedObject var list: PagedList<Item, Key>
    let emptyText: String
    /// 两边留多宽
    let side: CGFloat
    @ViewBuilder let bone: () -> Bone
    @ViewBuilder let card: (Item) -> Card

    var body: some View {
        Group {
            if list.waitingFirst {
                Skeleton {
                    LazyVStack(spacing: cardGap) {
                        ForEach(0..<boneCards, id: \.self) { _ in bone() }
                    }
                }
                .loadsMoreWhenShown(list)
            } else if list.items.isEmpty {
                Group {
                    if let error = list.error {
                        ListNote(error, action: "重试", perform: list.loadMore)
                    } else {
                        ListNote(emptyText)
                    }
                }
                .padding(.top, 20)
            } else {
                LazyVStack(spacing: cardGap) {
                    ForEach(Array(list.items.enumerated()), id: \.offset) { index, item in
                        card(item).loadsMore(list, at: index, of: list.items.count)
                    }
                    PagingStatus(list)
                }
            }
        }
        .padding(.horizontal, side)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }
}

/// 列表里的一张卡片，按下时变暗
private struct CardButton<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            content()
                .background(Theme.surfaceContainerLow)
                .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius))
    }
}

/// 卡片的占位底
private struct BoneCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.surfaceContainerLow, in: RoundedRectangle(cornerRadius: cardRadius))
    }
}

/// 主题帖和收藏卡片的占位：两行标题
private struct PostBone: View {
    var body: some View {
        BoneCard {
            VStack(alignment: .leading, spacing: 0) {
                TextBone(.titleMedium)
                TextBone(.titleMedium).widthFraction(titleTail)
            }
        }
    }
}

/// 评论卡片的占位：上面出自哪个帖子和楼层号，下面两行评论
private struct CommentBone: View {
    var body: some View {
        BoneCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    TextBone(.bodySmall).padding(.trailing, commentSourceGap)
                    TextBone(.labelSmall).frame(width: 24)
                }
                VStack(alignment: .leading, spacing: 0) {
                    TextBone(.bodyMedium)
                    TextBone(.bodyMedium).widthFraction(titleTail)
                }
            }
        }
    }
}
