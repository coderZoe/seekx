import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit

/// 跳到一层后那一层闪一下：先亮着停一会儿，再慢慢淡掉
private let flashHold: Double = 0.4
private let flashFade: Double = 1
/// 列表末尾的状态下面留的空，最后一层不贴着屏幕底边，也不被底部的楼层胶囊挡住
private let listEndSpace: CGFloat = 96
/// 底部的楼层胶囊和回复按钮离屏幕底边（避开系统的横条）多远，回复按钮离右边也是这么远
private let controlMargin: CGFloat = 16
/// 右下角回复按钮的大小、圆角、阴影和图标大小
private let replyButtonSize: CGFloat = 46
private let replyButtonCorner: CGFloat = 16
private let replyButtonElevation: CGFloat = 6
private let replyIconSize: CGFloat = 20
/// 楼层胶囊和两边的回复按钮（另一边空出一样宽，胶囊留在正中）之间至少空多少
private let controlGap: CGFloat = 8
/// 还没排出来的行先按这个高度估，排出来后换成真的高度
private let estimatedRowHeight: CGFloat = 120

/// 第一次加载时画的占位楼层，每层几行正文、每行多长，屏幕放不下的不画
private let floorBones: [[CGFloat]] = [
    [1, 1, 1, 0.62],
    [1, 0.78],
    [1, 0.4],
    [1, 1, 0.55],
    [0.7],
    [1, 0.86],
]

/// 楼层列表滚到了哪：scrolled 是往上滚过了，顶栏画分界线；titleHidden 是标题区不在屏幕上，顶栏显示标题；
/// shown 是看到了哪一层，以屏幕最下面那一行为准，滑动时一直在变，单独放着、只有底部的楼层胶囊盯它；
/// topFloor 是屏幕最上面那一行算在哪一层（打开只看楼主时记下，关掉时回到这里），只在用的时候读，不跟着刷新界面；
/// controlsHeight 是底部浮着的楼层胶囊和回复按钮连同离底边的距离一共多高，页面的提示排在它上面
final class FloorListState: ObservableObject {
    @Published fileprivate(set) var scrolled = false
    @Published fileprivate(set) var titleHidden = false
    let shown = ShownFloor()
    @Published fileprivate(set) var controlsHeight: CGFloat = 0
    fileprivate(set) var topFloor = 0
}

/// 看到了哪一层
final class ShownFloor: ObservableObject {
    @Published fileprivate(set) var floor = 0
}

/// 跳到一层楼后让它闪一下：floor 是正在闪的那一层，startedAt 是开始的时候；亮度只看过了多久（`level(at:)`），
/// 闪的途中才建出来的行（跳过去时才排出来的楼层）也按当时的亮度画。闪完 floor 变回 nil
private final class FloorFlash: ObservableObject {
    @Published private(set) var floor: Int?
    @Published private(set) var startedAt = Date.distantPast

    func play(_ floor: Int) {
        let now = Date.now
        self.floor = floor
        startedAt = now
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(flashHold + flashFade))
            if let self, startedAt == now { self.floor = nil }
        }
    }

    /// date 时的亮度：先亮着停 `flashHold` 秒，再用 `flashFade` 秒淡掉
    func level(at date: Date) -> Double {
        let fading = (date.timeIntervalSince(startedAt) - flashHold) / flashFade
        if fading <= 0 { return 1 }
        return fading >= 1 ? 0 : 1 - TimingCurve.easeOut.value(at: fading)
    }
}

/// 楼层列表：连续滑动，接近两端时取相邻的页，往上接了前面的页时屏幕上的楼层停在原地；
/// 列表移到某一层或回到最上面都在这里做（`PostFeed.jump`）；能下拉刷新。屏幕上出现的楼层每变一次交给 onFloorsSeen 一次。
/// onCompose 不为 nil 时右下角有回复按钮；bottomSpace 是页面底部被盖住多高（回复面板和键盘），列表能往上滚出这么多
struct FloorList: View {
    @ObservedObject var feed: PostFeed
    let onlyOp: OnlyOp
    let riskAlert: PostRiskAlert
    let rows: [PostRow]
    let context: ContentContext
    let actions: FloorActions?
    /// 不为 nil 时楼层作者的名字后面写等级
    let levels: MemberLevels?
    let state: FloorListState
    let onCompose: (() -> Void)?
    let bottomSpace: CGFloat
    let onFloorsSeen: ([Comment]) -> Void
    @State private var pull = PullRefresh()

    var body: some View {
        let pages = LoadedPages(first: feed.content.firstPage, last: feed.content.lastPage)
        FloorCollection(
            feed: feed,
            onlyOp: onlyOp,
            riskAlert: riskAlert,
            rows: rows,
            pages: pages,
            jump: feed.jump,
            context: context,
            actions: actions,
            levels: levels,
            state: state,
            pull: pull,
            bottomSpace: bottomSpace,
            onFloorsSeen: onFloorsSeen
        )
            .ignoresSafeArea(.container, edges: .bottom)
            .overlay(alignment: .top) { RefreshIndicator(pull) }
            .overlay(alignment: .bottom) { controls }
    }

    /// 底部正中是楼层胶囊，能回复时右下角是回复按钮，左边空出一样宽，胶囊留在正中
    private var controls: some View {
        HStack(alignment: .bottom, spacing: controlGap) {
            if onCompose != nil {
                Color.clear.frame(width: replyButtonSize, height: 0)
            }
            FloorControls(feed: feed, onlyOp: onlyOp, shown: state.shown)
                .frame(maxWidth: .infinity)
            if let onCompose {
                ReplyButton(action: onCompose)
            }
        }
        .padding(.horizontal, onCompose == nil ? 0 : controlMargin)
        .padding(.bottom, controlMargin)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { state.controlsHeight = $0 }
        .onDisappear { state.controlsHeight = 0 }
    }
}

/// 右下角的回复按钮：圆角方块，浅底带阴影，按下时变淡
private struct ReplyButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(icon: .reply)
                .sized(replyIconSize)
                .foregroundStyle(Theme.primary)
                .frame(width: replyButtonSize, height: replyButtonSize)
                .background(Theme.primaryContainer, in: RoundedRectangle(cornerRadius: replyButtonCorner))
                .elevation(replyButtonElevation)
                .contentShape(RoundedRectangle(cornerRadius: replyButtonCorner))
        }
        .buttonStyle(.fade)
        .accessibilityLabel("回复帖子")
    }
}

/// 列表里是第几页到第几页
private struct LoadedPages: Equatable {
    let first: Int
    let last: Int
}

/// 楼层列表用系统的集合视图排：它能在接上前面的页时把滚动位置调到让屏幕上的楼层停在原地，
/// 也能按真实的可见范围判断离两端还有几行；每一行是一个格子，格子里是 SwiftUI 画的这一行。
/// 更新时只用传进来的这些，不读随滚动变的可观察数据：更新时读过的会被 SwiftUI 记成依赖，滚动时就会反复更新
private struct FloorCollection: UIViewRepresentable {
    let feed: PostFeed
    let onlyOp: OnlyOp
    let riskAlert: PostRiskAlert
    let rows: [PostRow]
    let pages: LoadedPages
    /// 要移到哪一层，从这里传进来，变了时列表才会更新
    let jump: Jump?
    let context: ContentContext
    let actions: FloorActions?
    let levels: MemberLevels?
    let state: FloorListState
    let pull: PullRefresh
    let bottomSpace: CGFloat
    let onFloorsSeen: ([Comment]) -> Void

    func makeUIView(context: Context) -> FloorListView {
        FloorListView(feed: feed, onlyOp: onlyOp, riskAlert: riskAlert, state: state, pull: pull, onFloorsSeen: onFloorsSeen)
    }

    func updateUIView(_ view: FloorListView, context: Context) {
        view.show(rows, pages: pages, jump: jump, content: self.context, actions: actions, levels: levels)
        view.bottomSpace = bottomSpace
    }
}

private final class FloorListView: UIView, UICollectionViewDelegate {
    private let feed: PostFeed
    private let onlyOp: OnlyOp
    private let riskAlert: PostRiskAlert
    private let state: FloorListState
    private let pull: PullRefresh
    private let onFloorsSeen: ([Comment]) -> Void
    private let flash = FloorFlash()
    private let collection: UICollectionView
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>?
    private var rows: [String: PostRow] = [:]
    /// 列表里现在的行，按先后
    private var shownIDs: [String] = []
    /// 列表里每一行算在哪一层，和 shownIDs 一一对应
    private var positions: [Int] = []
    /// 列表里每层楼的评论，按楼层最上面一行（`FloorRow.Part.head`）记
    private var heads: [FloorID: Comment] = [:]
    /// 上次交出去的屏幕上的楼层，楼层的任何一行在屏幕上就算
    private var floorsOnScreen: Set<FloorID> = []
    private var content: ContentContext?
    private var actions: FloorActions?
    /// 查等级的那一处：不为 nil 时，屏幕上和下面快看到的楼层作者交给它（`reportLevels`）
    private var levels: MemberLevels?
    private var levelRanges: AsyncStream<LevelRange>.Continuation?
    private var levelsTask: Task<Void, Never>?
    /// 上次要交出去的等级范围
    private var levelRange: LevelRange?
    /// 滑动中等范围稳定了再交出去的那一次
    private var pendingRange: Task<Void, Never>?
    /// 上一次显示的是第几页到第几页，用来认出接上了前面的页
    private var shownPages: LoadedPages?
    /// 等列表有了尺寸、排好版再移过去的那一次；animated 是在已经显示着的楼层之间移动
    private var pendingJump: (jump: Jump, animated: Bool)?
    private var handledJump: Jump?

    init(feed: PostFeed, onlyOp: OnlyOp, riskAlert: PostRiskAlert, state: FloorListState, pull: PullRefresh, onFloorsSeen: @escaping ([Comment]) -> Void) {
        self.feed = feed
        self.onlyOp = onlyOp
        self.riskAlert = riskAlert
        self.state = state
        self.pull = pull
        self.onFloorsSeen = onFloorsSeen
        let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(estimatedRowHeight))
        let group = NSCollectionLayoutGroup.vertical(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
        collection = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: group)))
        super.init(frame: .zero)
        collection.backgroundColor = .clear
        collection.allowsSelection = false
        collection.alwaysBounceVertical = true
        collection.delegate = self
        addSubview(collection)
        let cell = UICollectionView.CellRegistration<UICollectionViewCell, String> { [weak self] cell, _, id in
            self?.configure(cell, id)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collection) { collection, indexPath, id in
            collection.dequeueConfiguredReusableCell(using: cell, for: indexPath, item: id)
        }
        pull.onHoldChange = { [weak self] hold in
            guard let self else { return }
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0) {
                self.collection.contentInset.top = hold
            }
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    deinit {
        levelRanges?.finish()
        levelsTask?.cancel()
        pendingRange?.cancel()
    }

    /// 页面底部被盖住多高（回复面板和键盘）：列表的末尾能往上滚出这么多，屏幕上的楼层不动
    var bottomSpace: CGFloat = 0 {
        didSet {
            if bottomSpace != oldValue { collection.contentInset.bottom = bottomSpace }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        collection.frame = bounds
        if let pending = pendingJump, bounds.height > 0 {
            pendingJump = nil
            collection.layoutIfNeeded()
            move(to: pending.jump, animated: pending.animated)
        }
        report()
    }

    /// 换上新的行：行有增减时才交给集合视图（接上了前面的页时，屏幕上第一个楼层的行停在原来的位置），显示着的格子直接用新的内容重画。
    /// 按滚动位置要做的事（顶栏、取相邻的页、移到某一层）都放到接下来排版时做
    func show(
        _ newRows: [PostRow],
        pages: LoadedPages,
        jump: Jump?,
        content: ContentContext,
        actions: FloorActions?,
        levels: MemberLevels?
    ) {
        guard let dataSource else { return }
        self.content = content
        self.actions = actions
        watchLevels(levels)
        let shownBefore = Set(rows.keys)
        rows = Dictionary(newRows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        heads = Dictionary(newRows.compactMap(\.head), uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        let ids = newRows.map(\.id).filter { seen.insert($0).inserted }
        if ids != shownIDs {
            let prepended = shownPages.map { pages.first < $0.first && pages.last == $0.last } ?? false
            let anchor = prepended ? firstFloorOnScreen() : nil
            // 先换上新的行号再交给集合视图：它换行的途中就按新的行报滚动（`report`），这里的行号要和它的对得上
            shownIDs = ids
            positions = floorPositions(ids.compactMap { rows[$0] })
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(ids)
            dataSource.apply(snapshot, animatingDifferences: false)
            if let anchor {
                collection.layoutIfNeeded()
                keep(anchor)
            }
        }
        redrawVisibleCells()
        shownPages = pages
        if let jump, jump != handledJump {
            handledJump = jump
            let target = jump.floor.map { FloorID(floor: $0, hot: false) }
            pendingJump = (jump, target.map { id in shownBefore.contains { rows[$0]?.opens(id) == true } } ?? false)
        }
        setNeedsLayout()
    }

    /// 屏幕上的格子换上现在的行、正文和楼层能做的事
    private func redrawVisibleCells() {
        guard let dataSource else { return }
        for indexPath in collection.indexPathsForVisibleItems {
            guard let id = dataSource.itemIdentifier(for: indexPath), let cell = collection.cellForItem(at: indexPath) else { continue }
            configure(cell, id)
        }
    }

    private func configure(_ cell: UICollectionViewCell, _ id: String) {
        guard let row = rows[id], let content else { return }
        let feed = feed
        let onlyOp = onlyOp
        let riskAlert = riskAlert
        let actions = actions
        let levels = levels
        let flash = flash
        cell.contentConfiguration = UIHostingConfiguration {
            FloorListRow(row: row, feed: feed, onlyOp: onlyOp, riskAlert: riskAlert, context: content, actions: actions, levels: levels, flash: flash)
                // 格子拿去显示别的行时，SwiftUI 里的状态不跟过去
                .id(id)
        }
        .margins(.all, 0)
        cell.backgroundConfiguration = .clear()
    }

    /// 屏幕上第一个楼层的行（往前取页那一行和标题不算），和它的上沿离屏幕上沿多远
    private func firstFloorOnScreen() -> (id: String, offset: CGFloat)? {
        guard let dataSource else { return nil }
        let top = collection.contentOffset.y + collection.safeAreaInsets.top
        for indexPath in collection.indexPathsForVisibleItems.sorted() {
            guard let id = dataSource.itemIdentifier(for: indexPath), case .floor = rows[id],
                  let frame = collection.layoutAttributesForItem(at: indexPath)?.frame, frame.maxY > top else { continue }
            return (id, frame.minY - collection.contentOffset.y)
        }
        return nil
    }

    /// 把滚动位置调到让 anchor 那一行离屏幕上沿还是原来那么远
    private func keep(_ anchor: (id: String, offset: CGFloat)) {
        guard let indexPath = dataSource?.indexPath(for: anchor.id), let frame = collection.layoutAttributesForItem(at: indexPath)?.frame else { return }
        collection.contentOffset.y = frame.minY - anchor.offset
    }

    /// 移到 jump 说的那一层，到了闪一下；为 nil 时回到最上面
    private func move(to jump: Jump, animated: Bool) {
        feed.jumpHandled()
        guard let dataSource else { return }
        guard let floor = jump.floor else {
            collection.setContentOffset(CGPoint(x: 0, y: -collection.adjustedContentInset.top), animated: false)
            return
        }
        let target = FloorID(floor: floor, hot: false)
        guard let id = shownIDs.first(where: { rows[$0]?.opens(target) == true }), let indexPath = dataSource.indexPath(for: id) else { return }
        collection.scrollToItem(at: indexPath, at: .top, animated: animated)
        flash.play(floor)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        report()
    }

    /// 按现在滚到的位置：下拉了多远、顶栏要不要画分界线和标题、最上面是哪一层；离两端不到 `floorLoadThreshold` 行时取相邻的页，
    /// 只看楼主停下了或者正在切换时不取
    private func report() {
        let top = collection.contentOffset.y + collection.safeAreaInsets.top
        let feed = feed
        pull.pull(-top, refresh: { await feed.refresh() })
        let scrolled = top > 0
        if state.scrolled != scrolled { state.scrolled = scrolled }
        let titleHidden = titleBottom().map { top >= $0 } ?? true
        if state.titleHidden != titleHidden { state.titleHidden = titleHidden }
        let shown = collection.indexPathsForVisibleItems.map(\.item)
        let floors = Set(shown.compactMap { shownIDs.indices.contains($0) ? rows[shownIDs[$0]]?.floorID : nil })
        if floors != floorsOnScreen {
            floorsOnScreen = floors
            onFloorsSeen(floors.compactMap { heads[$0] })
        }
        reportLevels(shown)
        guard let first = shown.min(), let last = shown.max() else { return }
        if positions.indices.contains(first) { state.topFloor = positions[first] }
        if positions.indices.contains(last), state.shown.floor != positions[last] { state.shown.floor = positions[last] }
        guard !onlyOp.paused, !onlyOp.switching else { return }
        if first < floorLoadThreshold { feed.loadPrevious() }
        if last >= collection.numberOfItems(inSection: 0) - floorLoadThreshold { feed.loadNext() }
    }

    /// 换上要不要查等级：从无到有时开始交范围，从有到无时停下
    private func watchLevels(_ next: MemberLevels?) {
        guard next !== levels else { return }
        levelRanges?.finish()
        levelsTask?.cancel()
        pendingRange?.cancel()
        levelRanges = nil
        levelsTask = nil
        levelRange = nil
        levels = next
        guard let next else { return }
        let (ranges, continuation) = AsyncStream<LevelRange>.makeStream()
        levelRanges = continuation
        levelsTask = Task { await next.show(ranges) }
        setNeedsLayout()
    }

    /// 屏幕上的楼层作者，和下面 `levelLookaheadFloors` 层的作者，各自从上到下、同一个人只算一次，交给等级查询；
    /// 滑动中范围稳定 `levelSettleTime` 才交，快速划过的楼层不查
    private func reportLevels(_ shown: [Int]) {
        guard let levelRanges, let first = shown.min(), let last = shown.max() else { return }
        let onScreen = distinct((first...last).compactMap(author))
        let below = shownIDs.indices.dropFirst(last + 1).lazy.compactMap { self.author($0) }.prefix(levelLookaheadFloors)
        let range = LevelRange(onScreen: onScreen, ahead: distinct(Array(below)).filter { !onScreen.contains($0) })
        guard range != levelRange else { return }
        levelRange = range
        pendingRange?.cancel()
        if collection.isTracking || collection.isDecelerating {
            pendingRange = Task { [weak self] in
                try? await Task.sleep(for: levelSettleTime)
                guard !Task.isCancelled else { return }
                self?.levelRanges?.yield(range)
            }
        } else {
            levelRanges.yield(range)
        }
    }

    /// 第 index 行是楼层最上面那一行时，那一层作者的 uid
    private func author(_ index: Int) -> Int? {
        guard shownIDs.indices.contains(index), case .floor(let row) = rows[shownIDs[index]], case .head(let comment) = row.part else { return nil }
        return comment.author.user.uid
    }

    /// 标题区的下沿；列表里没有标题区时为 nil
    private func titleBottom() -> CGFloat? {
        guard let id = shownIDs.first, case .title = rows[id] else { return nil }
        return collection.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame.maxY
    }
}

extension PostRow {
    /// 这一行是 id 这层楼最上面的一行
    fileprivate func opens(_ id: FloorID) -> Bool {
        if case .floor(let row) = self { row.id == id && row.opensFloor } else { false }
    }

    /// 这一行是楼层最上面那行时，那层楼和它的评论
    fileprivate var head: (FloorID, Comment)? {
        if case .floor(let row) = self, case .head(let comment) = row.part { (row.id, comment) } else { nil }
    }
}

/// 列表里的一行
private struct FloorListRow: View {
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
/// 盯着查到的用户等级，把 uid 的等级交给 content，还没查到时是 nil：等级查到了，这一层的头部跟着换上
private struct KnownLevel<Content: View>: View {
    @ObservedObject var levels: MemberLevels
    let uid: Int?
    @ViewBuilder let content: (Int?) -> Content

    var body: some View {
        content(uid.flatMap { levels.known[$0] })
    }
}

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

/// 底部正中：正在取跳转目标所在的页时写正在跳到第几层，下面是看到的楼层和总楼层，点了选要跳到哪一层；只看楼主时不能跳
private struct FloorControls: View {
    @ObservedObject var feed: PostFeed
    @ObservedObject var onlyOp: OnlyOp
    @ObservedObject var shown: ShownFloor
    @State private var choosing = false

    var body: some View {
        let shown = shown.floor
        let total = feed.content.floorCount
        VStack(spacing: 8) {
            if let pending = feed.pendingFloor {
                Pill("正在跳到 #\(pending)…", enabled: false) {}
            }
            Pill(total.map { "\(shown) / \($0)" } ?? "#\(shown)", enabled: !onlyOp.on) { choosing = true }
                .accessibilityLabel(total.map { "看到第 \(shown) 层，共 \($0) 层" } ?? "看到第 \(shown) 层")
                .accessibilityHint(onlyOp.on ? "" : "选择要跳到的楼层")
        }
        .modal(isPresented: $choosing) {
            FloorPicker(shown: shown, total: total ?? NodeSeek.lastFloorOfPage(feed.content.pageCount)) { feed.jumpTo($0) }
        }
    }
}

/// 浮在列表上的小胶囊：主色的字、浅底带阴影，按下时变淡；enabled 为 false 时点了没反应
private struct Pill: View {
    let text: String
    let enabled: Bool
    let action: () -> Void

    init(_ text: String, enabled: Bool, action: @escaping () -> Void) {
        self.text = text
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(verbatim: text)
                .textStyle(.labelLarge)
                .foregroundStyle(Theme.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Theme.surfaceContainerHighest, in: Capsule())
                .elevation(4)
                .minimumTapTarget()
        }
        .buttonStyle(.fade)
        .disabled(!enabled)
    }
}

/// 选要跳到哪一层：拖滑块，标题跟着写跳到第几层
private struct FloorPicker: View {
    let total: Int
    let onJump: (Int) -> Void
    @State private var floor: Double

    init(shown: Int, total: Int, onJump: @escaping (Int) -> Void) {
        self.total = total
        self.onJump = onJump
        _floor = State(initialValue: Double(min(shown, total)))
    }

    var body: some View {
        let target = Int(floor.rounded())
        AlertDialog(title: "跳到 #\(target)", actions: [DialogAction("取消"), DialogAction("跳转") { onJump(target) }]) {
            ValueSlider(value: $floor, in: 0...Double(max(total, 1))) { "第 \(Int($0.rounded())) 层" }
        }
    }
}

/// 列表末尾：加载中、失败，或者到底了。点"已经到底了"重新取最后一页，看有没有新回复。
/// 只看楼主时往后找写正在找第几页，停下了写后面还有几页没找和"继续找"
private struct EndStatus: View {
    @ObservedObject var feed: PostFeed
    @ObservedObject var onlyOp: OnlyOp

    var body: some View {
        let content = feed.content
        Group {
            if let error = feed.error {
                ListNote(error.message, action: error.gone ? nil : "重试", perform: feed.retry)
            } else if feed.loading, onlyOp.on {
                ProgressNote("正在往后找楼主的回复（第 \(content.lastPage + 1) / \(content.pageCount) 页）")
            } else if feed.loading {
                ListLoading()
            } else if onlyOp.paused {
                ListNote("后面 \(content.pageCount - content.lastPage) 页还没找", action: "继续找", perform: onlyOp.searchOn)
            } else if !content.hasMoreAfter {
                ListEnd("已经到底了", action: feed.reloadEnd)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, listEndSpace)
    }
}

/// 列表最上面：前面还有页时显示正在加载，没取到时写原因、能重试
private struct PreviousStatus: View {
    @ObservedObject var feed: PostFeed

    var body: some View {
        Group {
            if let error = feed.previousError {
                ListNote(error.message, action: error.gone ? nil : "重试", perform: feed.retryPrevious)
            } else {
                ListLoading()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
    }
}

/// 还没有内容时占满页面的状态：正在取时是楼层的占位，帖子不存在时只能返回，网络出错时可以重试。
/// opensAtStart 是从第 1 页打开，占位里画标题区；title 是打开前已经知道的标题
struct PageStatus: View {
    @ObservedObject var feed: PostFeed
    let title: String?
    let opensAtStart: Bool
    /// 登录着：占位的楼层底部画上引用和回复两个按钮
    let withActions: Bool
    let onBack: () -> Void

    var body: some View {
        if let error = feed.error, error.gone {
            StatusView(icon: Image(icon: .delete), title: "帖子不存在", detail: "可能已被删除，或者你没有查看权限", action: StatusAction("返回", action: onBack))
        } else if let error = feed.error {
            StatusView(icon: Image(icon: .warning), title: "加载失败", detail: error.message, action: StatusAction("重试", action: feed.retry))
        } else if feed.loading {
            Skeleton {
                VStack(spacing: 0) {
                    if opensAtStart { PostTitleBone(title: title) }
                    FloorBones(withActions: withActions)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
                .accessibilityHidden(true)
            }
        }
    }
}

/// 几层楼的占位，每层几行正文、每行多长照 `floorBones`
private struct FloorBones: View {
    let withActions: Bool

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(floorBones.enumerated()), id: \.offset) { _, lines in
                FloorBone(lines: lines, withActions: withActions)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 去掉重复的，留下第一次出现的，先后不变
private func distinct(_ uids: [Int]) -> [Int] {
    var seen = Set<Int>()
    return uids.filter { seen.insert($0).inserted }
}
