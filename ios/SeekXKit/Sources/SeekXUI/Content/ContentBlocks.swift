import SeekXCore
import SwiftUI

/// 网页给每级标题上下各留 5
private let headingMargin: CGFloat = 5
private let paragraphMargin: CGFloat = 7
private let blockMargin: CGFloat = 8
private let dividerMargin: CGFloat = 12
private let listMargin: CGFloat = 14
/// 列表项目前面序号或圆点占的宽度，序号靠右、和内容隔开 `listMarkerGap`
private let listIndent: CGFloat = 35
private let listMarkerGap: CGFloat = 8
private let quoteBarWidth: CGFloat = 4
private let quoteRadius: CGFloat = 4
/// 代码块、图片、表格的圆角
let boxRadius: CGFloat = 8
private let tableMinCellWidth: CGFloat = 120
private let quotePreviewLines = 3

/// 提示块左边竖条的宽度和右边的圆角，照网页
private let alertBarWidth: CGFloat = 3
private let alertRadius: CGFloat = 8
private let alertIconSize: CGFloat = 16
private let foldRadius: CGFloat = 12

/// 标签页选中的标签下面那道主色短线
private let tabMarkWidth: CGFloat = 18
private let tabMarkHeight: CGFloat = 3

/// 折叠块标题前的小三角
private let disclosureWidth: CGFloat = 6.4
private let disclosureHeight: CGFloat = 8

/// 一块内容，key 是它在页面里的位置，块里展开、选中这些样子按它记（`BlockStates`）；
/// trimTop 和 trimBottom 去掉紧贴楼层或容器边缘那一侧的间距；targets 是段落开头要标出的楼层
public struct ContentBlock: View {
    private let block: Block
    private let key: String
    private let context: ContentContext
    private let trimTop: Bool
    private let trimBottom: Bool
    private let targets: [Int]
    @Environment(\.contentHugsWidth) private var hugsWidth

    public init(_ block: Block, key: String, context: ContentContext, trimTop: Bool = false, trimBottom: Bool = false, targets: [Int] = []) {
        self.block = block
        self.key = key
        self.context = context
        self.trimTop = trimTop
        self.trimBottom = trimBottom
        self.targets = targets
    }

    public var body: some View {
        let margin = block.margin
        content
            .frame(maxWidth: hugsWidth ? nil : .infinity, alignment: .leading)
            .padding(.top, trimTop ? 0 : margin)
            .padding(.bottom, trimBottom ? 0 : margin)
    }

    @ViewBuilder
    private var content: some View {
        switch block {
        case .paragraph(let inlines): RichText(inlines, style: .bodyMedium, context: context, targets: targets)
        case .heading(let level, let inlines): RichText(inlines, style: .heading(level), context: context)
        case .bullets(let ordered, let items): BulletList(ordered: ordered, items: items, key: key, context: context)
        case .quote(let blocks): PlainQuote(blocks: blocks, key: key, context: context)
        case .floorQuote(let quote): FloorQuoteCard(quote: quote, context: context, onOpen: { context.openFloor(quote.floor) })
        case .code(let code): CodeBlockView(code: code, toasts: context.toasts)
        case .image(let url, let alt): ContentImage(url: url, alt: alt, context: context)
        case .table(let rows): ContentTable(rows: rows, key: key, context: context)
        case .tabs(let tabs): ContentTabs(tabs: tabs, key: key, context: context)
        case .alert(let alert): ContentAlert(alert: alert, key: key, context: context)
        case .details(let summary, let open, let blocks): ContentDetails(summary: summary, open: open, blocks: blocks, key: key, context: context)
        case .divider: Rectangle().fill(Theme.hairline).frame(height: 1)
        case .vote(let id):
            if let vote = context.vote { vote(id) } else { MetaText("投票 \(NodeSeek.voteLink(id))") }
        case .receive(let code):
            if let receive = context.receive { receive(code) } else { ReceiveCard(code: code, stats: nil, statsShown: false, onPay: nil) }
        }
    }
}

/// 分别回复多层时，开头不是段落的那一段前面单独一行标出回复的楼层，上下留和段落一样的间距
public struct ReplyMarks: View {
    private let targets: [Int]
    private let context: ContentContext
    private let trimTop: Bool

    public init(targets: [Int], context: ContentContext, trimTop: Bool = false) {
        self.targets = targets
        self.context = context
        self.trimTop = trimTop
    }

    public var body: some View {
        RichText([], style: .bodyMedium, context: context, targets: targets)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, trimTop ? 0 : paragraphMargin)
            .padding(.bottom, paragraphMargin)
    }
}

extension Block {
    fileprivate var margin: CGFloat {
        switch self {
        case .paragraph: paragraphMargin
        case .heading: headingMargin
        case .bullets: listMargin
        case .divider: dividerMargin
        default: blockMargin
        }
    }
}

/// 一组块，第一块的上间距和最后一块的下间距去掉，贴着容器的边；key 是这一组在页面里的位置
struct Blocks: View {
    let blocks: [Block]
    let key: String
    let context: ContentContext

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                ContentBlock(block, key: "\(key)/\(index)", context: context, trimTop: index == 0, trimBottom: index == blocks.count - 1)
            }
        }
    }
}

private struct BulletList: View {
    let ordered: Bool
    let items: [[Block]]
    let key: String
    let context: ContentContext
    @Environment(\.contentTextColor) private var textColor

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 0) {
                    Text(ordered ? "\(index + 1)." : "•")
                        .textStyle(.bodyMedium)
                        .foregroundStyle(textColor)
                        .frame(width: listIndent - listMarkerGap, alignment: .trailing)
                        .padding(.trailing, listMarkerGap)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(item.enumerated()), id: \.offset) { blockIndex, block in
                            ContentBlock(block, key: "\(key)/\(index).\(blockIndex)", context: context, trimTop: true, trimBottom: true)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

extension View {
    /// 引用的外观：左边一道竖条，浅色的底，右边两个角是圆的
    fileprivate func quoteBox() -> some View {
        background(Theme.softFill, in: UnevenRoundedRectangle(bottomTrailingRadius: quoteRadius, topTrailingRadius: quoteRadius))
            .overlay(alignment: .leading) { Rectangle().fill(Theme.outline).frame(width: quoteBarWidth) }
    }
}

private struct PlainQuote: View {
    let blocks: [Block]
    let key: String
    let context: ContentContext

    var body: some View {
        Blocks(blocks: blocks, key: key, context: context)
            .environment(\.contentTextColor, Theme.onSurfaceVariant)
            .foregroundStyle(Theme.onSurfaceVariant)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .quoteBox()
    }
}

/// 楼层引用的卡片：头像、名字、#楼层、时间和几行原文，头部排不进一行时，时间换到下一行靠右；onOpen 不为 nil 时点了跳到那一层，
/// trailing 放在时间后面（编辑框里是去掉这段引用的叉）
public struct FloorQuoteCard<Trailing: View>: View {
    private let quote: FloorQuote
    private let context: ContentContext
    private let onOpen: (() -> Void)?
    private let trailing: Trailing

    public init(quote: FloorQuote, context: ContentContext, onOpen: (() -> Void)?, @ViewBuilder trailing: () -> Trailing) {
        self.quote = quote
        self.context = context
        self.onOpen = onOpen
        self.trailing = trailing()
    }

    public var body: some View {
        if let onOpen {
            Button(action: onOpen) { card }
                .buttonStyle(.highlight)
        } else {
            card
        }
    }

    private var card: some View {
        let uid = context.uids[quote.name]
        return VStack(alignment: .leading, spacing: 4) {
            SplitRow(gap: 6) {
                HStack(spacing: 0) {
                    UserButton(uid: uid, name: quote.name, open: context.openUser) {
                        Avatar(uid: uid, size: 24)
                    }
                    Text(quote.name)
                        .textStyle(.labelLarge)
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .lineLimit(1)
                        .padding(.leading, 8)
                    MetaText("#\(quote.floor)")
                        .fixedSize()
                        .padding(.leading, 6)
                }
                HStack(spacing: 0) {
                    MetaText(quote.time).fixedSize()
                    trailing
                }
            }
            if !quote.preview.isEmpty {
                RichText(quote.preview, style: .bodyMedium, context: context, maxLines: quotePreviewLines, selectable: false)
                    .environment(\.contentTextColor, Theme.onSurfaceVariant)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .quoteBox()
    }
}

extension FloorQuoteCard where Trailing == EmptyView {
    public init(quote: FloorQuote, context: ContentContext, onOpen: (() -> Void)?) {
        self.init(quote: quote, context: context, onOpen: onOpen) { EmptyView() }
    }
}

/// 点了打开这个人的头像、名字，连同自己的位置和形状（shape）交出去，用户卡片挨着它弹出；open 为 nil 时只是显示
public struct UserButton<Label: View>: View {
    private let uid: Int?
    private let name: String?
    private let shape: AnchorShape
    private let open: OpenUser?
    private let label: Label
    @State private var place = WindowPlace()

    public init(uid: Int?, name: String?, shape: AnchorShape = .circle, open: OpenUser?, @ViewBuilder label: () -> Label) {
        self.uid = uid
        self.name = name
        self.shape = shape
        self.open = open
        self.label = label()
    }

    public var body: some View {
        if let open {
            Button { open(uid, name, CardAnchor(frame: place.frame, shape: shape)) } label: { label }
                .buttonStyle(.plainFade)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { place.frame = $0 }
                .accessibilityLabel(nameOrUid(name, uid))
        } else {
            label
        }
    }
}

/// 一块在窗口里的位置：只在点的时候读，滚动时记下来也不重画
private final class WindowPlace {
    var frame = CGRect.zero
}

/// 表格：列少时平分宽度，列多时左右滑
private struct ContentTable: View {
    let rows: [[TableCell]]
    let key: String
    let context: ContentContext
    @State private var width: CGFloat = 0

    var body: some View {
        let columns = rows.map(\.count).max() ?? 0
        if columns > 0 {
            let cellWidth = max(tableMinCellWidth, width / CGFloat(columns))
            HorizontalScroll {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                        if rowIndex > 0 {
                            Rectangle().fill(Theme.hairline).frame(width: cellWidth * CGFloat(columns), height: 1)
                        }
                        HStack(spacing: 0) {
                            ForEach(Array(row.enumerated()), id: \.offset) { cellIndex, cell in
                                if cellIndex > 0 {
                                    Rectangle().fill(Theme.hairline).frame(width: 1)
                                }
                                Blocks(blocks: cell.blocks, key: "\(key)/\(rowIndex).\(cellIndex)", context: context)
                                    .environment(\.contentTextWeight, cell.header ? .semibold : nil)
                                    .padding(8)
                                    .frame(width: cellWidth, alignment: .topLeading)
                                    .frame(maxHeight: .infinity, alignment: .topLeading)
                                    .background(Theme.fill.opacity(cell.header ? 1 : 0))
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: boxRadius))
            .overlay(RoundedRectangle(cornerRadius: boxRadius).strokeBorder(Theme.hairline, lineWidth: 1))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
    }
}

/// 提示块：左边一道类型色的竖条，同色的淡底，标题行是类型图标和站点给的标题；能折叠的点标题行展开、收起
private struct ContentAlert: View {
    let alert: SeekXCore.Alert
    let key: String
    let context: ContentContext
    @ObservedObject private var states: BlockStates

    init(alert: SeekXCore.Alert, key: String, context: ContentContext) {
        self.alert = alert
        self.key = key
        self.context = context
        states = context.blockStates
    }

    /// 展开着：用户点过就按点过的，没点过时照站点给的一开始的样子
    private var open: Bool { states.isOpen(key) ?? (alert.fold != .closed) }

    var body: some View {
        let accent = Theme.alertAccent(alert.kind)
        let open = open
        VStack(alignment: .leading, spacing: 0) {
            if alert.fold == .fixed {
                header(accent, open: open)
            } else {
                Button { states.setOpen(key, !open) } label: { header(accent, open: open) }
                    .buttonStyle(.plainFade)
                    .accessibilityHint(open ? "收起" : "展开")
            }
            if open {
                Blocks(blocks: alert.blocks, key: key, context: context).padding(.top, 6)
            }
        }
        .padding(.leading, alertBarWidth + 12)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.alertFill(alert.kind), in: UnevenRoundedRectangle(bottomTrailingRadius: alertRadius, topTrailingRadius: alertRadius))
        .overlay(alignment: .leading) { Rectangle().fill(accent).frame(width: alertBarWidth) }
    }

    private func header(_ accent: ThemeColor, open: Bool) -> some View {
        HStack(spacing: 7) {
            Image(icon: alert.kind.icon).sized(alertIconSize).foregroundStyle(accent)
            Text(alert.title)
                .textStyle(.titleSmall)
                .foregroundStyle(accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            if alert.fold != .fixed {
                Image(icon: .arrowRight)
                    .sized(20)
                    .foregroundStyle(accent)
                    .rotationEffect(.degrees(open ? 90 : 0))
            }
        }
        .contentShape(Rectangle())
    }
}

extension AlertKind {
    /// 提示块类型的图标，和网页的一样（GitHub Octicons）
    public var icon: Icon {
        switch self {
        case .note: .alertNote
        case .tip: .alertTip
        case .important: .alertImportant
        case .warning: .alertWarning
        case .caution: .alertCaution
        }
    }
}

/// 折叠块：灰底圆角，标题前一个小三角，点标题展开，三角转向下，标题下面一道细线隔开内容
private struct ContentDetails: View {
    let summary: String
    /// 站点给的一开始是不是展开的
    let open: Bool
    let blocks: [Block]
    let key: String
    let context: ContentContext
    @ObservedObject private var states: BlockStates

    init(summary: String, open: Bool, blocks: [Block], key: String, context: ContentContext) {
        self.summary = summary
        self.open = open
        self.blocks = blocks
        self.key = key
        self.context = context
        states = context.blockStates
    }

    var body: some View {
        let open = states.isOpen(key) ?? open
        VStack(alignment: .leading, spacing: 0) {
            Button { states.setOpen(key, !open) } label: {
                HStack(spacing: 7) {
                    Image(icon: .disclosure)
                        .resizable()
                        .frame(width: disclosureWidth, height: disclosureHeight)
                        .foregroundStyle(Theme.onSurfaceVariant)
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Text(summary)
                        .textStyle(.bodyMedium)
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plainFade)
            .accessibilityHint(open ? "收起" : "展开")
            if open {
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.top, 10).padding(.bottom, 9)
                Blocks(blocks: blocks, key: key, context: context)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: foldRadius))
    }
}

/// 标签页：灰底圆角块，上面一排标签放不下时左右滑，选中的加粗、下面一道主色短线，标签和内容之间一道细线
private struct ContentTabs: View {
    let tabs: [ContentTab]
    let key: String
    let context: ContentContext
    @ObservedObject private var states: BlockStates

    init(tabs: [ContentTab], key: String, context: ContentContext) {
        self.tabs = tabs
        self.key = key
        self.context = context
        states = context.blockStates
    }

    var body: some View {
        let selected = states.selectedTab(key)
        VStack(alignment: .leading, spacing: 0) {
            HorizontalScroll {
                HStack(spacing: 0) {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                        TabTitle(title: tab.title, selected: index == selected) { states.selectTab(key, index) }
                    }
                }
                .padding(.horizontal, 6)
            }
            .background(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 1) }
            if tabs.indices.contains(selected) {
                Blocks(blocks: tabs[selected].blocks, key: "\(key)/\(selected)", context: context)
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: foldRadius))
    }
}

/// 标签页上的一个标签：选中的字加粗，底边一道主色短线压在下面那道细线上
private struct TabTitle: View {
    let title: String
    let selected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            Text(title)
                .textStyle(.labelLarge)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected ? Theme.onSurface : Theme.onSurfaceVariant)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) {
                    if selected {
                        Capsule().fill(Theme.primary).frame(width: tabMarkWidth, height: tabMarkHeight)
                    }
                }
        }
        .buttonStyle(.plainFade)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
