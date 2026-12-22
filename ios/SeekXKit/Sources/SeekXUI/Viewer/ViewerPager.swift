import SwiftUI
import UIKit

/// 最多放大到几倍
private let maxZoom: CGFloat = 6
/// 双击放大到几倍
private let doubleTapZoom: CGFloat = 2.5
/// 往下拖得超过页面高度的这么多，松手就关掉
private let dismissDistance: CGFloat = 0.15
/// 往下甩得这么快（点每秒），松手就关掉
private let dismissSpeed: CGFloat = 800
/// 往下拖时图跟着缩小，拖满一屏时缩到这么大
private let draggedScale: CGFloat = 0.6
/// 解图按屏幕宽度的几倍：双击放大后字还清楚
private let decodeWidthFactor: CGFloat = 2

/// 看图时页面上发生的事，交给外面
struct ViewerEvents {
    /// 正显示第几张，翻过一半就算
    let shown: (Int) -> Void
    /// 停在第几张
    let settled: (Int) -> Void
    /// 单击：关掉
    let tap: () -> Void
    /// 长按第几张
    let longPress: (Int) -> Void
    /// 往下拖了多远（0 到 1），松手弹回时变回 0
    let drag: (CGFloat) -> Void
    /// 往下拖得够远或者甩得够快，关掉
    let dismiss: () -> Void
}

/// 看图的翻页：系统的集合视图横着一页一张图，左右滑换；每页是能缩放的系统滚动视图，放大后拖到图边上接着滑就到下一张。
/// 没放大时往下拖，图跟着手指走、慢慢缩小，拖够了松手就关掉
struct ViewerPager: UIViewRepresentable {
    let urls: [String]
    let start: Int
    let events: ViewerEvents

    func makeUIView(context: Context) -> ViewerPagerView {
        ViewerPagerView(start: start)
    }

    func updateUIView(_ view: ViewerPagerView, context: Context) {
        view.show(urls, events: events, siteImage: context.environment.siteImage)
    }
}

final class ViewerPagerView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let collection: UICollectionView
    private let layout = UICollectionViewFlowLayout()
    private let dismissPan = UIPanGestureRecognizer()
    private let panRule = DismissPanRule()
    private var urls: [String] = []
    private var events: ViewerEvents?
    private var siteImage: @MainActor @Sendable (String, Int?) async -> LoadedImage? = { _, _ in nil }
    /// 正显示的那一张；还没有尺寸时是一开始要看的那张，排好版后翻到它
    private var page: Int
    /// 正在按新的尺寸重排：这时是系统在挪滚动位置，不当成翻页
    private var resizing = false

    init(start: Int) {
        page = start
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        collection.backgroundColor = .clear
        collection.isPagingEnabled = true
        collection.showsHorizontalScrollIndicator = false
        collection.contentInsetAdjustmentBehavior = .never
        collection.register(ViewerCell.self, forCellWithReuseIdentifier: ViewerCell.reuse)
        collection.dataSource = self
        collection.delegate = self
        addSubview(collection)

        panRule.pager = self
        dismissPan.delegate = panRule
        dismissPan.addTarget(self, action: #selector(dragged))
        addGestureRecognizer(dismissPan)
        collection.panGestureRecognizer.require(toFail: dismissPan)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.require(toFail: doubleTap)
        addGestureRecognizer(tap)
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(longPressed)))
    }

    required init?(coder: NSCoder) {
        nil
    }

    func show(_ urls: [String], events: ViewerEvents, siteImage: @escaping @MainActor @Sendable (String, Int?) async -> LoadedImage?) {
        self.events = events
        self.siteImage = siteImage
        guard urls != self.urls else { return }
        let shown = self.urls
        self.urls = urls
        if !collection.frame.isEmpty, !shown.isEmpty, urls.count > shown.count, urls.starts(with: shown) {
            // 排过版以后后面接上了更多的图：只加在后面，正看着的那张不动
            collection.insertItems(at: (shown.count..<urls.count).map { IndexPath(item: $0, section: 0) })
        } else {
            page = min(page, max(urls.count - 1, 0))
            collection.reloadData()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard collection.frame.size != bounds.size else { return }
        resizing = true
        collection.frame = bounds
        layout.itemSize = bounds.size
        layout.invalidateLayout()
        // 第一次有尺寸、转屏后都停在正看着的那一张。排之前就定好：排完再定，系统会先发现旧位置超出了新的内容，接着往回滑
        collection.contentOffset.x = CGFloat(page) * bounds.width
        collection.layoutIfNeeded()
        resizing = false
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        urls.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ViewerCell.reuse, for: indexPath)
        if let cell = cell as? ViewerCell {
            cell.yield(to: dismissPan)
            cell.show(urls[indexPath.item], width: decodeWidth, siteImage: siteImage)
        }
        return cell
    }

    /// 解图按多少像素宽：屏幕宽度的 `decodeWidthFactor` 倍
    private var decodeWidth: Int {
        Int((bounds.width * traitCollection.displayScale * decodeWidthFactor).rounded(.up))
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !resizing, bounds.width > 0, !urls.isEmpty else { return }
        let shown = min(max(Int((scrollView.contentOffset.x / bounds.width).rounded()), 0), urls.count - 1)
        if shown != page {
            page = shown
            events?.shown(shown)
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        events?.settled(page)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { events?.settled(page) }
    }

    /// 滑出屏幕的那张还原成整张放进页面的大小，滑回来时不是放大着的
    func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
        (cell as? ViewerCell)?.zoom.fit()
    }

    fileprivate var currentCell: ViewerCell? {
        collection.cellForItem(at: IndexPath(item: page, section: 0)) as? ViewerCell
    }

    @objc private func tapped() {
        events?.tap()
    }

    @objc private func doubleTapped(_ tap: UITapGestureRecognizer) {
        guard let zoom = currentCell?.zoom else { return }
        zoom.toggleZoom(at: tap.location(in: zoom))
    }

    @objc private func longPressed(_ press: UILongPressGestureRecognizer) {
        if press.state == .began { events?.longPress(page) }
    }

    @objc private func dragged(_ pan: UIPanGestureRecognizer) {
        guard let zoom = currentCell?.zoom, bounds.height > 0 else { return }
        let moved = pan.translation(in: self)
        let progress = min(max(moved.y / bounds.height, 0), 1)
        switch pan.state {
        case .changed:
            let scale = 1 - (1 - draggedScale) * progress
            zoom.transform = CGAffineTransform(translationX: moved.x, y: moved.y).scaledBy(x: scale, y: scale)
            events?.drag(progress)
        case .ended where pan.velocity(in: self).y > dismissSpeed || progress > dismissDistance:
            events?.dismiss()
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0) {
                zoom.transform = .identity
            }
            events?.drag(0)
        default:
            break
        }
    }
}

/// 往下拖关掉的手势什么时候开始：正看着的那张没放大，手指往下走得比横着快
private final class DismissPanRule: NSObject, UIGestureRecognizerDelegate {
    weak var pager: ViewerPagerView?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, let pager, let zoom = pager.currentCell?.zoom, zoom.isFitted else { return false }
        let velocity = pan.velocity(in: pager)
        return velocity.y > abs(velocity.x)
    }
}

/// 看图的一页：能缩放的一张图，取图时什么也不显示，取不到时写一句
private final class ViewerCell: UICollectionViewCell {
    static let reuse = "page"
    let zoom = ZoomView()
    private let failure = UILabel()
    private var loading: Task<Void, Never>?
    private var yielded = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(zoom)
        failure.text = "图片加载失败"
        failure.textColor = Theme.contentOnDarkVariant.uiColor(in: .dark)
        failure.isHidden = true
        contentView.addSubview(failure)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 往下拖时图带着变形，只设大小和中心：带变形时设 frame 的结果没有定义，图会跳走。
        // 滚动视图的 bounds 原点是滚到的位置，不动它
        zoom.bounds.size = contentView.bounds.size
        zoom.center = CGPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        let textScale = UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: traitCollection) / 100
        failure.font = TextStyle.bodyMedium.uiFont(scale: textScale)
        failure.sizeToFit()
        failure.center = CGPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
    }

    /// 往下拖关掉的手势先判断：它不要时，这一页才挪放大了的图
    func yield(to dismissPan: UIPanGestureRecognizer) {
        guard !yielded else { return }
        yielded = true
        zoom.panGestureRecognizer.require(toFail: dismissPan)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        loading?.cancel()
        zoom.transform = .identity
        zoom.picture = nil
        failure.isHidden = true
    }

    func show(_ url: String, width: Int, siteImage: @escaping @MainActor @Sendable (String, Int?) async -> LoadedImage?) {
        loading?.cancel()
        loading = Task { [weak self] in
            let picture = await siteImage(url, width)
            guard !Task.isCancelled, let self else { return }
            zoom.picture = picture
            failure.isHidden = picture != nil
            zoom.accessibilityLabel = picture == nil ? nil : "图片"
        }
    }
}

/// 一张能缩放的图：系统的滚动视图双指缩放、放大后拖着挪，图比页面小的方向居中；
/// 缩放 1 倍是整张放进页面，最多放大 `maxZoom` 倍
final class ZoomView: UIScrollView, UIScrollViewDelegate {
    private let imageView = AnimatedImageView()
    private var fittedFor = CGSize.zero

    var picture: LoadedImage? {
        didSet {
            imageView.picture = picture
            fit()
        }
    }

    /// 没放大，整张图放在页面里
    var isFitted: Bool {
        zoomScale <= minimumZoomScale + 0.01
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = maxZoom
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        imageView.contentMode = .scaleAspectFit
        isAccessibilityElement = true
        accessibilityTraits = .image
        addSubview(imageView)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != fittedFor { fit() }
        // 图比页面小的方向居中。缩放时图带着变形，只设中心；放大后的大小就是 contentSize
        let content = contentSize
        imageView.center = CGPoint(
            x: content.width < bounds.width ? bounds.width / 2 : content.width / 2,
            y: content.height < bounds.height ? bounds.height / 2 : content.height / 2
        )
    }

    /// 回到整张放进页面的大小
    func fit() {
        fittedFor = bounds.size
        zoomScale = 1
        let fitted = fittedSize
        imageView.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        setNeedsLayout()
    }

    /// 双击：没放大时以手指的位置为中心放大到 `doubleTapZoom` 倍，放大着时还原；point 是在这一页里的位置
    func toggleZoom(at point: CGPoint) {
        guard isFitted else {
            setZoomScale(minimumZoomScale, animated: true)
            return
        }
        let center = imageView.convert(point, from: self)
        let size = CGSize(width: bounds.width / doubleTapZoom, height: bounds.height / doubleTapZoom)
        zoom(to: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height), animated: true)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        setNeedsLayout()
    }

    /// 整张图放进页面时的大小；还没有图时占满页面
    private var fittedSize: CGSize {
        guard let size = picture?.still.size, size.width > 0, size.height > 0, bounds.width > 0, bounds.height > 0 else { return bounds.size }
        let factor = min(bounds.width / size.width, bounds.height / size.height)
        return CGSize(width: size.width * factor, height: size.height * factor)
    }
}
