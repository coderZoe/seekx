/// "引用"按钮写的标记里，发布时间和编辑时间前面的字
let quoteTimePrefix = "发布于"
let quoteEditPrefix = "，编辑于"

/// 站点"回复"按钮生成的标记：一个 @名字 加一个楼层链接。end 是标记之后的位置
private struct Marker {
    let target: ReplyTarget
    let end: Int
}

/// 段落里的一段：开头的标记和后面的文字
private struct Piece {
    let markers: [Marker]
    let inlines: [Inline]
}

/// 由引用块的内容得到内容块：开头是"引用"按钮生成的标记时是楼层引用，否则是普通引用
func quoteBlock(_ blocks: [Block]) -> Block {
    guard case .paragraph(let first) = blocks.first, let head = quoteHead(first) else { return .quote(blocks) }
    let rest = (head.rest.isEmpty ? [] : [Block.paragraph(head.rest)]) + blocks.dropFirst()
    return .floorQuote(FloorQuote(floor: head.target.floor, name: head.target.name, time: head.time, blocks: rest.map(markQuotedReplies)))
}

/// 按回复标记分段：标记之后的内容属于它指向的楼层，连续的标记共用后面的内容
func toSections(_ blocks: [Block]) -> [ReplySection] {
    var sections: [ReplySection] = []
    var targets: [ReplyTarget] = []
    var content: [Block] = []

    func close() {
        if !targets.isEmpty || !content.isEmpty {
            sections.append(ReplySection(targets: targets, blocks: content))
        }
        targets = []
        content = []
    }

    for block in blocks {
        guard case .paragraph(let inlines) = block else {
            content.append(block)
            continue
        }
        for piece in splitAtMarkers(inlines) {
            if !piece.markers.isEmpty {
                if !content.isEmpty { close() }
                targets += piece.markers.map(\.target)
            }
            if !piece.inlines.isEmpty {
                content.append(.paragraph(piece.inlines))
            }
        }
    }
    close()
    return sections
}

private func quoteHead(_ inlines: [Inline]) -> (target: ReplyTarget, time: String, rest: [Inline])? {
    guard let marker = markerAt(inlines, 0), case .text(let time)? = inlines[safe: marker.end],
          time.text.trimmedStart.hasPrefix(quoteTimePrefix) else { return nil }
    let rest = Array(inlines.dropFirst(marker.end + 1)).trimLeadingBlank()
    return (marker.target, String(time.text.trimmed.trimmingPrefix(quoteTimePrefix)).trimmed, rest)
}

/// 引用原文里的回复标记不是这条评论的回复关系，换成小标记，指向楼主的不显示
private func markQuotedReplies(_ block: Block) -> Block {
    guard case .paragraph(let inlines) = block else { return block }
    var result: [Inline] = []
    var rest = inlines
    while let first = rest.first {
        if let marker = markerAt(rest, 0) {
            if marker.target.floor != opFloor {
                result.append(.replyMark(floor: marker.target.floor))
            }
            rest = Array(rest.dropFirst(marker.end)).trimLeadingBlank()
        } else {
            result.append(first)
            rest.removeFirst()
        }
    }
    return .paragraph(result)
}

/// 预览里正文段落的回复标记换成 [Inline.reply]，和编辑框里一样显示成回复标签，标记后面的文字照原样
func markReplies(_ block: Block) -> Block {
    guard case .paragraph(let inlines) = block else { return block }
    var result: [Inline] = []
    var index = 0
    while index < inlines.count {
        if let marker = markerAt(inlines, index) {
            result.append(.reply(marker.target))
            index = marker.end
        } else {
            result.append(inlines[index])
            index += 1
        }
    }
    return .paragraph(result)
}

/// 在标记处切开段落。标记之间没有文字时算连续的标记，文字归最后一组标记
private func splitAtMarkers(_ inlines: [Inline]) -> [Piece] {
    var pieces: [Piece] = []
    var markers: [Marker] = []
    var text: [Inline] = []
    var index = 0
    while index < inlines.count {
        guard let marker = markerAt(inlines, index) else {
            text.append(inlines[index])
            index += 1
            continue
        }
        if text.contains(where: { !$0.isBlank }) {
            pieces.append(Piece(markers: markers, inlines: text.trimLeadingBlank()))
            markers = []
        }
        text = []
        markers.append(marker)
        index = marker.end
    }
    pieces.append(Piece(markers: markers, inlines: text.trimLeadingBlank()))
    return pieces
}

private func markerAt(_ inlines: [Inline], _ index: Int) -> Marker? {
    guard case .mention(let name)? = inlines[safe: index] else { return nil }
    var next = index + 1
    if inlines[safe: next]?.isBlank == true { next += 1 }
    guard case .floorLink(let floor)? = inlines[safe: next] else { return nil }
    return Marker(target: ReplyTarget(floor: floor, name: name), end: next + 1)
}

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
