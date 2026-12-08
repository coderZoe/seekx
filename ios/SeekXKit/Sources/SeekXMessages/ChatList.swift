import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit

private let estimatedRowHeight: CGFloat = 60

/// 离最下面这么近就算停在最下面
private let bottomSlack: CGFloat = 2

/// 对话列表的滚动状态：上面有藏到顶栏后面的消息时，顶栏画分界线
@Observable
final class ChatListState {
    fileprivate(set) var scrolled = false
}

/// 对话的消息，最新的在最下面：打开时停在最下面；停在最下面时来了新消息、或者最新一条是我刚发的，接着停在最下面，往上翻着时不动；
/// 列表变矮（弹出键盘）时停在最下面的照样停在最下面。不满一屏时贴着下面排。topInset 是最上面被浮着的提醒压住多高。
/// 用系统的集合视图排，每一行是一个格子，格子里是 SwiftUI 画的这一行
struct ChatList: UIViewRepresentable {
    let rows: [ChatRow]
    let topInset: CGFloat
    let myUid: Int?
    let peerName: String?
    let myName: String?
    let context: ContentContext
    let state: ChatListState
    let onOpenSender: (Int) -> Void
    let onFailed: (Int) -> Void

    func makeUIView(context: Context) -> ChatListView {
        ChatListView(state: state)
    }

    func updateUIView(_ view: ChatListView, context: Context) {
        let content = self.context
        let siteImage = context.environment.siteImage
        let (myUid, peerName, myName, onOpenSender, onFailed) = (myUid, peerName, myName, onOpenSender, onFailed)
        view.show(rows, topInset: topInset) { row in
            ChatRowView(row: row, myUid: myUid, peerName: peerName, myName: myName, context: content, onOpenSender: onOpenSender, onFailed: onFailed)
                .environment(\.siteImage, siteImage)
        }
    }
}

/// 对话里的一行：时间，或者一条消息
private struct ChatRowView: View {
    let row: ChatRow
    let myUid: Int?
    let peerName: String?
    let myName: String?
    let context: ContentContext
    let onOpenSender: (Int) -> Void
    let onFailed: (Int) -> Void

    var body: some View {
        switch row {
        case .time(let label, _):
            ChatTime(label: label)
        case .message(let message, let outgoing):
            let mine = message.senderUid == myUid
            MessageBubble(
                message: message,
                mine: mine,
                senderName: mine ? myName : peerName,
                outgoing: outgoing?.state,
                context: context,
                onOpenSender: { onOpenSender(message.senderUid) },
                onFailed: { if let outgoing { onFailed(outgoing.key) } }
            )
        }
    }
}

/// 集合视图排完一次就告诉外面：格子量出真实高度、列表变矮变高时，要停在最下面的接着停在最下面
private final class ChatCollectionView: UICollectionView {
    var onLayout: () -> Void = {}

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout()
    }
}

final class ChatListView: UIView, UICollectionViewDelegate {
    private let state: ChatListState
    private let collection: ChatCollectionView
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>?
    private var rows: [String: ChatRow] = [:]
    private var shownIDs: [String] = []
    private var cellContent: ((ChatRow) -> AnyView)?
    private var topInset: CGFloat = 0
    /// 停在最下面：用户自己滑到最下面、打开时、我刚发了一条时是，用户往上滑开就不是
    private var pinned = true

    init(state: ChatListState) {
        self.state = state
        let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(estimatedRowHeight))
        let group = NSCollectionLayoutGroup.vertical(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
        collection = ChatCollectionView(frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: group)))
        super.init(frame: .zero)
        collection.backgroundColor = .clear
        collection.allowsSelection = false
        collection.alwaysBounceVertical = true
        // 列表底下隔着输入条，系统跟着手指收键盘的做法接不上，一开始拖就收起
        collection.keyboardDismissMode = .onDrag
        collection.delegate = self
        collection.onLayout = { [weak self] in self?.keepPlace() }
        addSubview(collection)
        let cell = UICollectionView.CellRegistration<UICollectionViewCell, String> { [weak self] cell, _, id in
            self?.configure(cell, id)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collection) { collection, indexPath, id in
            collection.dequeueConfiguredReusableCell(using: cell, for: indexPath, item: id)
        }
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        collection.frame = bounds
    }

    /// 换上新的行：行有增减时交给集合视图，最新一条是我刚发的就回到最下面；显示着的格子直接用新的内容重画
    func show<Row: View>(_ newRows: [ChatRow], topInset: CGFloat, content: @escaping (ChatRow) -> Row) {
        guard let dataSource else { return }
        cellContent = { AnyView(content($0)) }
        rows = Dictionary(newRows.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let ids = newRows.map(\.id)
        if ids != shownIDs {
            if ids.last != shownIDs.last, newRows.last?.sending == true { pinned = true }
            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(ids)
            dataSource.apply(snapshot, animatingDifferences: false)
            shownIDs = ids
        }
        for indexPath in collection.indexPathsForVisibleItems {
            guard let id = dataSource.itemIdentifier(for: indexPath), let cell = collection.cellForItem(at: indexPath) else { continue }
            configure(cell, id)
        }
        self.topInset = topInset
        collection.setNeedsLayout()
    }

    private func configure(_ cell: UICollectionViewCell, _ id: String) {
        guard let row = rows[id], let cellContent else { return }
        cell.contentConfiguration = UIHostingConfiguration {
            cellContent(row)
                // 格子拿去显示别的行时，SwiftUI 里的状态不跟过去
                .id(id)
        }
        .margins(.all, 0)
        cell.backgroundConfiguration = .clear()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView.isTracking || scrollView.isDecelerating { pinned = distanceToBottom() <= bottomSlack }
        reportScrolled()
    }

    /// 排完一次以后：不满一屏时贴着下面，停在最下面的接着停在最下面
    private func keepPlace() {
        let visible = collection.bounds.height - collection.safeAreaInsets.top - collection.safeAreaInsets.bottom
        let top = topInset + max(0, visible - topInset - collection.contentSize.height)
        if abs(collection.contentInset.top - top) > 0.5 { collection.contentInset.top = top }
        if pinned, !collection.isTracking, !collection.isDecelerating, distanceToBottom() > 0.5 {
            collection.contentOffset.y = bottomOffset()
        }
        reportScrolled()
    }

    private func bottomOffset() -> CGFloat {
        max(collection.contentSize.height + collection.adjustedContentInset.bottom - collection.bounds.height, -collection.adjustedContentInset.top)
    }

    private func distanceToBottom() -> CGFloat {
        bottomOffset() - collection.contentOffset.y
    }

    private func reportScrolled() {
        let scrolled = collection.contentOffset.y > -collection.adjustedContentInset.top + 0.5
        if state.scrolled != scrolled { state.scrolled = scrolled }
    }
}
