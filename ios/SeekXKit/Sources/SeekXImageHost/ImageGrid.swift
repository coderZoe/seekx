import SeekXCore
import SeekXUI
import SwiftUI
import UIKit

/// 缩略图格子最窄多宽，一行能放几个就放几个
private let tileMinWidth: CGFloat = 110
private let tileGap: CGFloat = 3
private let checkSize: CGFloat = 22
private let checkIcon: CGFloat = 14
private let checkBorder: CGFloat = 2
/// 没选中的圆圈里压暗多少，让白边在浅色图片上也看得见
private let checkShade = 0.2
/// 格子下面"共 N 张"那一行估计多高，排出来后换成真的
private let footerEstimate: CGFloat = 44

/// 格子里的两段：图片，和最下面"共 N 张"那一行
nonisolated private enum GridSection: Hashable, Sendable {
    case images, footer
}

/// 最下面那一行的编号，和图片的编号分开
private let footerID = "footer"

/// 图片排成的缩略图格子，用系统的集合视图：selected 不为 nil 时在选择，点一张选一张，横着划过几张连着选、划到上下边时跟着滚，都是系统自带的多选；
/// 不在选择时点一张调 onOpen（第几张），长按一张调 onLongPress（进入选择）。选中的变了调 onSelect
struct ImageGrid: UIViewRepresentable {
    let images: [HostedImage]
    let selected: Set<String>?
    let uploading: Bool
    @Binding var scrolled: Bool
    let onOpen: (Int) -> Void
    let onSelect: (Set<String>) -> Void
    let onLongPress: (String) -> Void

    func makeUIView(context: Context) -> GridView {
        GridView()
    }

    func updateUIView(_ view: GridView, context: Context) {
        view.events = GridEvents(scrolled: { scrolled = $0 }, open: onOpen, select: onSelect, longPress: onLongPress)
        view.show(images, selected: selected, uploading: uploading, siteImage: context.environment.siteImage)
    }
}

/// 格子交给外面的事
struct GridEvents {
    let scrolled: (Bool) -> Void
    let open: (Int) -> Void
    let select: (Set<String>) -> Void
    let longPress: (String) -> Void
}

final class GridView: UIView, UICollectionViewDelegate {
    var events: GridEvents?
    private let collection: UICollectionView
    private var dataSource: UICollectionViewDiffableDataSource<GridSection, String>?
    private var images: [String: HostedImage] = [:]
    private var order: [String] = []
    private var uploading = false
    private var siteImage: @MainActor @Sendable (String, Int?) async -> LoadedImage? = { _, _ in nil }

    init() {
        let layout = UICollectionViewCompositionalLayout { section, environment in
            if section == 1 {
                let size = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .estimated(footerEstimate))
                return NSCollectionLayoutSection(group: .vertical(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)]))
            }
            let width = environment.container.effectiveContentSize.width
            let columns = max(1, Int((width + tileGap) / (tileMinWidth + tileGap)))
            let side = (width - tileGap * CGFloat(columns - 1)) / CGFloat(columns)
            let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(widthDimension: .absolute(side), heightDimension: .absolute(side)))
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(side)),
                repeatingSubitem: item,
                count: columns
            )
            group.interItemSpacing = .fixed(tileGap)
            let images = NSCollectionLayoutSection(group: group)
            images.interGroupSpacing = tileGap
            return images
        }
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        collection.backgroundColor = .clear
        collection.alwaysBounceVertical = true
        collection.allowsSelection = true
        collection.allowsMultipleSelectionDuringEditing = true
        collection.delegate = self
        addSubview(collection)
        let tile = UICollectionView.CellRegistration<UICollectionViewCell, String> { [weak self] cell, _, id in
            self?.configureTile(cell, id)
        }
        let footer = UICollectionView.CellRegistration<UICollectionViewCell, String> { [weak self] cell, _, _ in
            self?.configureFooter(cell)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: collection) { collection, indexPath, id in
            id == footerID
                ? collection.dequeueConfiguredReusableCell(using: footer, for: indexPath, item: id)
                : collection.dequeueConfiguredReusableCell(using: tile, for: indexPath, item: id)
        }
        collection.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPressed)))
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        collection.frame = bounds
    }

    func show(_ images: [HostedImage], selected: Set<String>?, uploading: Bool, siteImage: @escaping @MainActor @Sendable (String, Int?) async -> LoadedImage?) {
        guard let dataSource else { return }
        self.siteImage = siteImage
        self.images = Dictionary(images.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ids = images.map(\.id)
        let idsChanged = ids != order || dataSource.snapshot().numberOfSections == 0
        let uploadingChanged = uploading != self.uploading
        order = ids
        self.uploading = uploading
        if idsChanged {
            var snapshot = NSDiffableDataSourceSnapshot<GridSection, String>()
            snapshot.appendSections([.images, .footer])
            snapshot.appendItems(ids, toSection: .images)
            snapshot.appendItems([footerID], toSection: .footer)
            dataSource.apply(snapshot, animatingDifferences: false)
        }
        // 最下面那一行写着张数和在不在上传，换了就重画
        if idsChanged || uploadingChanged {
            var footer = dataSource.snapshot()
            footer.reconfigureItems([footerID])
            dataSource.apply(footer, animatingDifferences: false)
        }
        match(selected)
    }

    /// 集合视图的选中跟着外面的：在选择时进入编辑、选上外面选中的那些，不在选择时都取消
    private func match(_ selected: Set<String>?) {
        guard let dataSource else { return }
        let editing = selected != nil
        if collection.isEditing != editing { collection.isEditing = editing }
        let wanted = Set((selected ?? []).compactMap { dataSource.indexPath(for: $0) })
        let current = Set(collection.indexPathsForSelectedItems ?? [])
        for indexPath in current.subtracting(wanted) { collection.deselectItem(at: indexPath, animated: false) }
        for indexPath in wanted.subtracting(current) { collection.selectItem(at: indexPath, animated: false, scrollPosition: []) }
    }

    private func configureTile(_ cell: UICollectionViewCell, _ id: String) {
        guard let image = images[id] else { return }
        let siteImage = siteImage
        cell.configurationUpdateHandler = { cell, state in
            cell.contentConfiguration = UIHostingConfiguration {
                Thumbnail(image: image, checked: state.isEditing ? state.isSelected : nil)
                    .environment(\.siteImage, siteImage)
            }
            .margins(.all, 0)
        }
        cell.backgroundConfiguration = .clear()
    }

    private func configureFooter(_ cell: UICollectionViewCell) {
        let uploading = uploading
        let count = order.count
        cell.contentConfiguration = UIHostingConfiguration {
            Group {
                if uploading { ProgressNote("正在上传…") } else { ListNote("共 \(count) 张") }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .margins(.all, 0)
        cell.backgroundConfiguration = .clear()
    }

    /// 选中的图片，按格子的先后
    private var selectedIDs: Set<String> {
        Set((collection.indexPathsForSelectedItems ?? []).compactMap { dataSource?.itemIdentifier(for: $0) }.filter { $0 != footerID })
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        dataSource?.itemIdentifier(for: indexPath) != footerID
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if collectionView.isEditing {
            events?.select(selectedIDs)
        } else {
            collectionView.deselectItem(at: indexPath, animated: false)
            events?.open(indexPath.item)
        }
    }

    func collectionView(_ collectionView: UICollectionView, didDeselectItemAt indexPath: IndexPath) {
        if collectionView.isEditing { events?.select(selectedIDs) }
    }

    /// 在选择时横着划、两指划都能连着选
    func collectionView(_ collectionView: UICollectionView, shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath) -> Bool {
        collectionView.isEditing
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        events?.scrolled(scrollView.contentOffset.y + scrollView.adjustedContentInset.top > 0)
    }

    /// 不在选择时长按一张：进入选择并选中它
    @objc private func longPressed(_ press: UILongPressGestureRecognizer) {
        guard press.state == .began, !collection.isEditing,
              let indexPath = collection.indexPathForItem(at: press.location(in: collection)),
              let id = dataSource?.itemIdentifier(for: indexPath), id != footerID else { return }
        events?.longPress(id)
    }
}

/// 一格缩略图，铺满正方形；缩略图取不到时换原图。checked 不为 nil 时在选择，右上角画圆圈，选中的打勾
private struct Thumbnail: View {
    let image: HostedImage
    let checked: Bool?
    @Environment(\.siteImage) private var load
    @State private var picture: LoadedImage?

    var body: some View {
        Color.clear
            .background(Theme.softFill)
            .overlay {
                if let picture {
                    LoadedImageView(picture, contentMode: .scaleAspectFill)
                }
            }
            .clipped()
            .overlay(alignment: .topTrailing) {
                if let checked { SelectionCheck(checked: checked).padding(6) }
            }
            .accessibilityElement()
            .accessibilityLabel(image.filename)
            .accessibilityAddTraits(checked == true ? .isSelected : [])
            .task(id: image.id) {
                picture = await load(image.thumbnail, nil)
                if picture == nil { picture = await load(image.url, nil) }
            }
    }
}

/// 选择时右上角的圆圈：选中是主题色底上的勾，没选中是白边的半透明圈
private struct SelectionCheck: View {
    let checked: Bool

    var body: some View {
        ZStack {
            Circle().fill(checked ? Theme.primary.color : Color.black.opacity(checkShade))
            Circle().strokeBorder(Color.white, lineWidth: checkBorder)
            if checked {
                Image(icon: .check).sized(checkIcon).foregroundStyle(Theme.onPrimary)
            }
        }
        .frame(width: checkSize, height: checkSize)
    }
}
