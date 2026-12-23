import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 列表里的一行
struct FloorListRow: View {
    let row: PostRow
    let feed: PostFeed
    let onlyOp: OnlyOp
    let riskAlert: PostRiskAlert
    let context: ContentContext
    let actions: FloorActions?
    let levels: MemberLevels?
    @ObservedObject var flash: FloorFlash

    var body: some View {
        switch row {
        case .previousPages:
            PreviousStatus(feed: feed)
        case .title(let info):
            PostTitleView(info: info)
        case .hotTitle:
            HotTitle()
        case .allTitle(let text, let count):
            AllTitle(text: text, count: count)
        case .floor(let floorRow):
            let flashing = !floorRow.id.hot && floorRow.id.floor == flash.floor
            FloorRowView(row: floorRow, feed: feed, riskAlert: riskAlert, context: context, actions: actions, levels: levels)
                .background {
                    if flashing {
                        TimelineView(.animation) { timeline in
                            Rectangle().fill(Theme.tertiaryContainer.opacity(flash.level(at: timeline.date)))
                        }
                    }
                }
        case .switching:
            Skeleton { FloorBones(withActions: actions != nil) }
        case .end:
            EndStatus(feed: feed, onlyOp: onlyOp)
        }
    }
}

/// 一层楼里的一行，左右留出页边；是楼层最后一行时下面画贯穿屏幕的分隔线
private struct FloorRowView: View {
    let row: FloorRow
    let feed: PostFeed
    let riskAlert: PostRiskAlert
    let context: ContentContext
    let actions: FloorActions?
    let levels: MemberLevels?

    var body: some View {
        VStack(spacing: 0) {
            part.padding(.horizontal, 16)
            if row.divider { FloorDivider() }
        }
    }

    /// 这一层里的正文：点的图算在这一层
    private var floorContext: ContentContext {
        var context = context
        context.floor = row.id.floor
        return context
    }

    @ViewBuilder
    private var part: some View {
        switch row.part {
        case .head(let comment):
            if let levels {
                KnownLevel(levels: levels, uid: comment.author.user.uid) { level in
                    FloorHead(comment: comment, context: floorContext, hot: row.id.hot && comment.hot, level: level)
                }
            } else {
                FloorHead(comment: comment, context: floorContext, hot: row.id.hot && comment.hot, level: nil)
            }
        case .folded(let open):
            FoldedFloor(floor: row.id.floor, open: open) { feed.toggleFolded(row.id.floor) }
        case .content(let block, let targets, let first, let last):
            ContentBlock(block, key: row.key, context: floorContext, trimTop: first, trimBottom: last, targets: targets)
        case .marks(let targets, let first):
            ReplyMarks(targets: targets, context: floorContext, trimTop: first)
        case .riskAlert(let text):
            RiskAlertCard(text: text, onDismiss: riskAlert.dismiss)
        case .signature(let inlines):
            Signature(inlines, context: floorContext)
        case .foot(let comment, let replyCount, let expanded):
            FloorFoot(comment: comment, replyCount: replyCount, expanded: expanded, actions: actions) { feed.toggleReplies(row.id) }
        case .replies(let entries, let folded, let hasMoreAfter):
            ReplyList(entries: entries, folded: folded, hasMoreAfter: hasMoreAfter, context: floorContext, onFindMore: feed.loadNext) {
                feed.toggleReplies(row.id)
            }
        }
    }
}

/// 楼层之间的分隔线，贯穿整个屏幕
struct FloorDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 0.5)
    }
}
