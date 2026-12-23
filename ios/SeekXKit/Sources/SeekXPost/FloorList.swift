import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit

/// 还没排出来的行先按这个高度估，排出来后换成真的高度
private let estimatedRowHeight: CGFloat = 120

/// 楼层列表滚到了哪：scrolled 是往上滚过了，顶栏画分界线；titleHidden 是标题区不在屏幕上，顶栏显示标题；
/// shown 是看到了哪一层，以屏幕最下面那一行为准，滑动时一直在变，单独放着、只有底部的楼层胶囊盯它；
/// viewedFloor 是现在看的那一层：屏幕最上面那一行往下的第一层，下面没有楼层时是上面最近的一层，热门回复不算；帖子的标题还在屏幕上、
/// 或者列表里没有楼层时为 nil（停在帖子开头），只在用的时候读，不跟着刷新界面；
/// controlsHeight 是底部浮着的楼层胶囊和回复按钮连同离底边的距离一共多高，页面的提示排在它上面
final class FloorListState: ObservableObject {
    @Published fileprivate(set) var scrolled = false
    @Published fileprivate(set) var titleHidden = false
    let shown = ShownFloor()
    @Published fileprivate(set) var controlsHeight: CGFloat = 0
    fileprivate(set) var viewedFloor: Int?
}

/// 看到了哪一层
final class ShownFloor: ObservableObject {
    @Published fileprivate(set) var floor = 0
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
            .overlay(alignment: .bottom) {
                FloorControls(feed: feed, onlyOp: onlyOp, shown: state.shown, onCompose: onCompose)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { state.controlsHeight = $0 }
                    .onDisappear { state.controlsHeight = 0 }
            }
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
    /// 屏幕上和下面快看到的楼层作者交给它查等级（`reportLevels`）
    private let levels = LevelLookup()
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
        self.levels.use(levels)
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
        let levels = levels.source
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
        if shownIDs.indices.contains(first) { state.viewedFloor = titleHidden ? viewedFloor(top: first) : nil }
        if positions.indices.contains(last), state.shown.floor != positions[last] { state.shown.floor = positions[last] }
        guard !onlyOp.paused, !onlyOp.switching else { return }
        if first < floorLoadThreshold { feed.loadPrevious() }
        if last >= collection.numberOfItems(inSection: 0) - floorLoadThreshold { feed.loadNext() }
    }

    /// 屏幕上的楼层作者，和下面 `levelLookaheadFloors` 层的作者，各自从上到下、同一个人只算一次，交给等级查询
    private func reportLevels(_ shown: [Int]) {
        guard levels.source != nil, let first = shown.min(), let last = shown.max() else { return }
        let onScreen = distinct((first...last).compactMap(author))
        let below = shownIDs.indices.dropFirst(last + 1).lazy.compactMap { self.author($0) }.prefix(levelLookaheadFloors)
        let range = LevelRange(onScreen: onScreen, ahead: distinct(Array(below)).filter { !onScreen.contains($0) })
        levels.report(range, scrolling: collection.isTracking || collection.isDecelerating)
    }

    /// 第 index 行是楼层最上面那一行时，那一层作者的 uid
    private func author(_ index: Int) -> Int? {
        guard shownIDs.indices.contains(index), case .floor(let row) = rows[shownIDs[index]], case .head(let comment) = row.part else { return nil }
        return comment.author.user.uid
    }

    /// 屏幕最上面是第 top 行时看的是哪一层：往下第一个楼层的行所在的那一层，下面没有时是上面最近的一层，热门回复不算；列表里没有楼层时为 nil
    private func viewedFloor(top: Int) -> Int? {
        func listedFloor(_ index: Int) -> Int? {
            guard case .floor(let row) = rows[shownIDs[index]], !row.id.hot else { return nil }
            return row.id.floor
        }
        for index in top..<shownIDs.count { if let floor = listedFloor(index) { return floor } }
        for index in (0..<top).reversed() { if let floor = listedFloor(index) { return floor } }
        return nil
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

/// 去掉重复的，留下第一次出现的，先后不变
private func distinct(_ uids: [Int]) -> [Int] {
    var seen = Set<Int>()
    return uids.filter { seen.insert($0).inserted }
}
