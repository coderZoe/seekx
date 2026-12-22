import SeekXCore
import SeekXData

/// 帖子页列表的一行。一层楼拆成多行，长帖滚动时只排屏幕上的部分
enum PostRow: Identifiable, Equatable {
    /// 列表不是从第 1 页开始时，最上面接着往前取的那一行
    case previousPages
    /// 标题区：award 是精品，locked 是只读，readLimit 是要多少级才能看
    case title(PostTitleInfo)
    /// 热门回复的小标题
    case hotTitle
    /// 楼层列表上面的小标题：平常是"全部回复"和回复数，只看楼主时是"楼主的回复"，不写数
    case allTitle(String, count: Int?)
    case floor(FloorRow)
    /// 打开或关掉只看楼主时，主楼下面代替楼层的占位（`OnlyOp.switching`）
    case switching
    case end

    var id: String {
        switch self {
        case .previousPages: "previous"
        case .title: "title"
        case .hotTitle: "hot-title"
        case .allTitle: "all-title"
        case .floor(let row): row.key
        case .switching: "switching"
        case .end: "end"
        }
    }

    /// 这一行属于哪一层楼，不属于楼层时为 nil
    var floorID: FloorID? {
        if case .floor(let row) = self { row.id } else { nil }
    }
}

/// 标题区要显示的
struct PostTitleInfo: Equatable {
    let title: String?
    let categoryName: String?
    let award: Bool
    let locked: Bool
    let readLimit: ReadLimit?
    let views: Int?
    let comments: Int?
    let collections: Int
}

/// 属于某一层楼的一行
struct FloorRow: Equatable {
    enum Part: Equatable {
        case head(Comment)
        /// 屏蔽的人的楼层选了折叠时，代替整层的一行"已屏蔽的回复 · #N"；open 是点开了，下面照常接着这一层
        case folded(open: Bool)
        /// 一块正文；targets 是这一段开头要标出的楼层，只有分别回复多层时才有；first 和 last 表示这是楼层的第一块和最后一块
        case content(Block, targets: [Int], first: Bool, last: Bool)
        /// 分别回复多层时，开头不是段落的一段前面单独一行标出回复的楼层；first 表示这是楼层的第一行内容
        case marks(targets: [Int], first: Bool)
        /// 一楼正文下面的交易风险提醒，是网页上的原话
        case riskAlert(String)
        /// 正文下面的签名
        case signature([Inline])
        case foot(Comment, replyCount: Int, expanded: Bool)
        /// folded 是折着显示的回复（屏蔽的人的）的楼层号
        case replies([ReplyEntry], folded: Set<Int>, hasMoreAfter: Bool)
    }

    let part: Part
    let id: FloorID
    let key: String
    /// 下面紧跟着别的楼层或热门回复的小标题，要用分隔线隔开
    let separated: Bool

    /// 这一行是一层楼最上面的一行，跳到这一层时停在它上面
    var opensFloor: Bool {
        switch part {
        case .head, .folded: true
        default: false
        }
    }

    /// 这一行是楼层的最后一行，下面画分隔线
    var divider: Bool {
        switch part {
        case .folded(let open): !open && separated
        case .foot(_, _, let expanded): !expanded && separated
        case .replies: separated
        default: false
        }
    }
}

/// 帖子里一层楼怎么显示：作者没被屏蔽的照常；被屏蔽的，folding 为 false 时不在列表里（和网页一样），为 true 时折成一行，unfolded 里点开了的照常显示
struct FloorVisibility {
    let blocks: BlockList
    let folding: Bool
    let unfolded: Set<Int>

    /// 作者被屏蔽了
    func blocked(_ comment: Comment) -> Bool { blocks.hides(comment.author.user.uid) }

    /// 列表里有这一层：照常显示，或者折着
    func listed(_ comment: Comment) -> Bool { folding || !blocked(comment) }

    /// 这一层的内容看得到：作者没被屏蔽，或者折着但点开了
    func open(_ comment: Comment) -> Bool { !blocked(comment) || (folding && unfolded.contains(comment.floor)) }
}

/// 把已加载的内容拍平成列表的行：标题（不从第 1 页开始时是往前取页的那一行）、主楼、热门回复、其余楼层，屏蔽的人的楼层照 visibility 不显示或折着；
/// riskAlert 是一楼正文下面的交易风险提醒；onlyOp 为 true 时只看楼主（`OnlyOp`），switching 为 true 时主楼下面只有一块占位；signatures 为 false 时不要签名那几行
func buildRows(_ content: PostContent, visibility: FloorVisibility, riskAlert: String?, onlyOp: Bool, switching: Bool, signatures: Bool) -> [PostRow] {
    var rows: [PostRow] = []
    let shown = { (comment: Comment) in visibility.listed(comment) && (!onlyOp || comment.author.isOp) }
    let atStart = content.firstPage == 1
    let first = content.comments.first.flatMap { $0.floor == 0 ? $0 : nil }
    if atStart {
        rows.append(.title(PostTitleInfo(
            title: content.title,
            categoryName: content.categoryName,
            award: content.award,
            locked: content.locked,
            readLimit: content.readLimit,
            views: content.views,
            comments: content.floorCount,
            collections: content.collectionCount
        )))
    } else if !switching {
        rows.append(.previousPages)
    }
    let builder = FloorRowBuilder(content: content, visibility: visibility, signatures: signatures)
    if switching {
        if let first, shown(first) { rows += builder.rows(of: first, hot: false, separated: true, riskAlert: riskAlert) }
        rows.append(.switching)
        return rows
    }
    let hot = onlyOp ? [] : content.hot.filter(visibility.listed)
    let showHot = atStart && !hot.isEmpty
    let others = content.comments.dropFirst(first == nil ? 0 : 1).filter(shown)
    let opTitled = onlyOp && atStart
    if let first, shown(first) {
        rows += builder.rows(of: first, hot: false, separated: showHot || (!opTitled && !others.isEmpty), riskAlert: riskAlert)
    }
    if showHot {
        rows.append(.hotTitle)
        for (index, comment) in hot.enumerated() {
            rows += builder.rows(of: comment, hot: true, separated: index < hot.count - 1)
        }
        rows.append(.allTitle("全部回复", count: content.floorCount))
    }
    if opTitled { rows.append(.allTitle("楼主的回复", count: nil)) }
    for (index, comment) in others.enumerated() {
        rows += builder.rows(of: comment, hot: false, separated: index < others.count - 1)
    }
    rows.append(.end)
    return rows
}

/// 帖子里的一张图：在第 floor 层
struct FloorImage: Equatable {
    let floor: Int
    let url: String
}

/// 列表里显示着的楼层里的图片，从第 from 层开始，不含表情，按楼层从上到下；只看楼主时只有楼主的。热门回复在下面的楼层里也有，按楼层只算一次
func galleryImages(_ content: PostContent, visibility: FloorVisibility, onlyOp: Bool, from: Int) -> [FloorImage] {
    content.comments
        .filter { $0.floor >= from && visibility.open($0) && (!onlyOp || $0.author.isOp) }
        .flatMap { comment in comment.body.images.map { FloorImage(floor: comment.floor, url: $0.url) } }
}

/// 每一行算在哪一层：楼层的行是它自己的楼层号，别的行（小标题、热门回复）跟着它上面最近的一层，上面还没有楼层时是 0
func floorPositions(_ rows: [PostRow]) -> [Int] {
    var current = 0
    return rows.map { row in
        if case .floor(let floorRow) = row, !floorRow.id.hot { current = floorRow.id.floor }
        return current
    }
}

/// 一层楼的行：屏蔽的人的楼层先是折着的那一行，没点开就只有这一行；楼层下面的回复照 visibility 不显示或折着
private struct FloorRowBuilder {
    let content: PostContent
    let visibility: FloorVisibility
    let signatures: Bool

    func rows(of comment: Comment, hot: Bool, separated: Bool, riskAlert: String? = nil) -> [PostRow] {
        let id = FloorID(floor: comment.floor, hot: hot)
        let prefix = "\(comment.floor)\(hot ? "h" : "")"
        func row(_ part: FloorRow.Part, _ key: String) -> PostRow {
            .floor(FloorRow(part: part, id: id, key: "\(prefix)-\(key)", separated: separated))
        }
        var rows: [PostRow] = []
        if visibility.blocked(comment) {
            let open = visibility.open(comment)
            rows.append(row(.folded(open: open), "folded"))
            if !open { return rows }
        }
        rows.append(row(.head(comment), "head"))
        let parts = floorParts(comment)
        for (index, part) in parts.enumerated() {
            if let block = part.block {
                rows.append(row(.content(block, targets: part.targets, first: index == 0, last: index == parts.count - 1), "\(index)"))
            } else {
                rows.append(row(.marks(targets: part.targets, first: index == 0), "\(index)"))
            }
        }
        if let riskAlert { rows.append(row(.riskAlert(riskAlert), "risk")) }
        if signatures, !comment.signature.isEmpty { rows.append(row(.signature(comment.signature), "signature")) }
        let entries = (content.replies[comment.floor] ?? []).filter { visibility.listed($0.comment) }
        let expanded = content.expanded.contains(id)
        rows.append(row(.foot(comment, replyCount: entries.count, expanded: expanded), "foot"))
        if expanded {
            let folded = Set(entries.filter { visibility.blocked($0.comment) }.map(\.comment.floor))
            rows.append(row(.replies(entries, folded: folded, hasMoreAfter: content.hasMoreAfter), "replies"))
        }
        return rows
    }

    /// 一层楼的内容：每一块和它开头要标出的楼层，段落开头的标在段落前面，别的块开头时单独占一行（这一行的块为 nil）
    private func floorParts(_ comment: Comment) -> [(block: Block?, targets: [Int])] {
        comment.body.sections.flatMap { section -> [(block: Block?, targets: [Int])] in
            let targets = comment.body.interleaved ? section.shownTargets.map(\.floor) : []
            if targets.isEmpty {
                return section.blocks.map { ($0, []) }
            }
            if case .paragraph = section.blocks.first {
                return section.blocks.enumerated().map { index, block in (block, index == 0 ? targets : []) }
            }
            return [(nil, targets)] + section.blocks.map { ($0, []) }
        }
    }
}
