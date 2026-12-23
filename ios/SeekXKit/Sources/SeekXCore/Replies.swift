public enum ReplyKind: Hashable, Sendable {
    case reply, quote
}

/// 某层收到的一条回复：preview 是对这层说的那段，alsoFloors 是同一段同时回复的其他楼层
public struct ReplyEntry: Hashable, Sendable {
    public let comment: Comment
    public let kind: ReplyKind
    public let preview: [Inline]
    public let alsoFloors: [Int]
}

/// 由已加载的楼层算出每层收到的回复，楼主那层不计
func collectReplies(_ comments: [Comment]) -> [Int: [ReplyEntry]] {
    var replies: [Int: [ReplyEntry]] = [:]
    for comment in comments.uniqued(by: \.floor).sorted(by: { $0.floor < $1.floor }) {
        let body = comment.body
        let replied = body.replyTargets.map(\.floor)
        for target in body.replyTargets {
            let sections = body.interleaved ? body.sections.filter { $0.targets.contains(target) } : body.sections
            let others = body.interleaved ? [] : replied.filter { $0 != target.floor }
            replies[target.floor, default: []].append(ReplyEntry(comment: comment, kind: .reply, preview: sections.ownBlocks().flatInlines(), alsoFloors: others))
        }
        let repliedSet = Set(replied)
        for floor in body.quotedFloors.filter({ !repliedSet.contains($0) && $0 != opFloor }) {
            replies[floor, default: []].append(ReplyEntry(comment: comment, kind: .quote, preview: body.sections.ownBlocks().flatInlines(), alsoFloors: []))
        }
    }
    return replies
}
