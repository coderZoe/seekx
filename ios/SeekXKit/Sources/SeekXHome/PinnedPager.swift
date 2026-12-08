import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI
import UIKit

/// 翻页一共几页：停着时正中是正显示的帖子，两边各放前后两个，停下来之前最多能连着翻两页
private let pagerSlots = 5
private let centerSlot = pagerSlots / 2

/// 自动换下一个时滑过去的样子：0.32 秒，先快后慢
private let slideDuration: CFTimeInterval = 0.32
private let slideCurve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.4, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1))

/// 轮播翻到了哪：current 是正显示第几个帖子，小圆点跟着它；round 在每次停下来、或者到点时手指按着没换时加一，自动换的计时从这时重新算。
/// 翻页的视图把自己登记在这里，计时到了由它换下一个
@Observable
final class PinnedCarouselState {
    fileprivate(set) var current = 0
    fileprivate(set) var round = 0
    @ObservationIgnored fileprivate weak var pager: PinnedPagerView?

    /// 换下一个；手指按着、拖着、滑着时不换，计时从头算
    func advance() {
        pager?.advance()
    }
}

/// 轮播的翻页：一个帖子一页、首尾相接，左右滑换，点一下打开那个帖子
struct PinnedPager: UIViewRepresentable {
    let posts: [PostSummary]
    let marked: Records<Int, Visit>
    let state: PinnedCarouselState
    let onOpenPost: (PostSummary) -> Void

    func makeUIView(context: Context) -> PinnedPagerView {
        let view = PinnedPagerView(state: state)
        state.pager = view
        return view
    }

    func updateUIView(_ view: PinnedPagerView, context: Context) {
        view.show(posts, marked: marked, onOpenPost: onOpenPost)
    }
}

/// 翻页的视图：系统的滚动视图横着一页页翻。停着时正中那页是正显示的帖子，两边依次是前后的帖子；
/// 每次停下来都把位置挪回正中、两边换上新的前后帖子，所以往哪边都能一直翻下去，页数不随翻过多少变
final class PinnedPagerView: UIView, UIScrollViewDelegate {
    private let scrollView = PagerScrollView()
    private let state: PinnedCarouselState
    /// 从左到右的各页，第一次有帖子时建；挪回正中时整排轮转，只有转到另一头的页换内容
    private var slots: [UIView & UIContentView] = []
    private var posts: [PostSummary] = []
    private var marked = Records<Int, Visit>()
    private var onOpenPost: (PostSummary) -> Void = { _ in }
    /// 停着时正中那页是第几个帖子；翻页的视图被拆掉重建时，从记着的那个接着显示
    private var shownPost: Int
    private var slide: Slide?
    private var frameLink: CADisplayLink?

    init(state: PinnedCarouselState) {
        self.state = state
        shownPost = state.current
        super.init(frame: .zero)
        scrollView.isPagingEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.scrollsToTop = false
        scrollView.delegate = self
        scrollView.onAccessibilityScroll = { [weak self] direction in self?.accessibilityPage(direction) ?? false }
        addSubview(scrollView)
    }

    required init?(coder: NSCoder) {
        nil
    }

    func show(_ posts: [PostSummary], marked: Records<Int, Visit>, onOpenPost: @escaping (PostSummary) -> Void) {
        guard !posts.isEmpty else { return }
        self.posts = posts
        self.marked = marked
        self.onOpenPost = onOpenPost
        shownPost %= posts.count
        if slots.isEmpty {
            slots = (0..<pagerSlots).map { configuration(for: $0).makeContentView() }
            slots.forEach(scrollView.addSubview)
            setNeedsLayout()
        } else {
            for index in slots.indices { slots[index].configuration = configuration(for: index) }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let resized = scrollView.frame.size != bounds.size
        scrollView.frame = bounds
        scrollView.contentSize = CGSize(width: bounds.width * CGFloat(pagerSlots), height: bounds.height)
        placeSlots()
        if resized {
            stopSlide()
            scrollView.contentOffset.x = bounds.width * CGFloat(centerSlot)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // 换到一半被移出屏幕：直接换完
        if window == nil, let slide {
            stopSlide()
            scrollView.contentOffset.x = slide.to
            settle()
        }
    }

    /// 换下一个：用 `slideCurve` 的快慢按屏幕刷新一帧帧挪过去，途中手指按上来就交给手指。
    /// 手指按着、拖着、滑着或者正在换时不换，计时从头算
    fileprivate func advance() {
        let width = scrollView.bounds.width
        guard window != nil, slide == nil, width > 0, !scrollView.isTracking, !scrollView.isDragging, !scrollView.isDecelerating else {
            state.round += 1
            return
        }
        let from = scrollView.contentOffset.x
        slide = Slide(from: from, to: from + width, start: CACurrentMediaTime())
        let link = CADisplayLink(target: FrameTarget(self), selector: #selector(FrameTarget.tick))
        link.add(to: .main, forMode: .common)
        frameLink = link
    }

    fileprivate func step(_ link: CADisplayLink) {
        guard let slide else { return }
        let progress = min(1, (link.targetTimestamp - slide.start) / slideDuration)
        scrollView.contentOffset.x = slide.from + (slide.to - slide.from) * slideCurve.value(at: progress)
        if progress >= 1 {
            stopSlide()
            settle()
        }
    }

    private func stopSlide() {
        frameLink?.invalidate()
        frameLink = nil
        slide = nil
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        publishCurrent()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        stopSlide()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        settle()
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        settle()
    }

    /// 停下来了：位置挪回正中，计时从头算。整排页跟着轮转，看得见的那页随位置一起挪、内容不变，只有转到另一头的页换上新的帖子
    private func settle() {
        let width = scrollView.bounds.width
        guard width > 0, !posts.isEmpty else { return }
        let shift = Int((scrollView.contentOffset.x / width).rounded()) - centerSlot
        if shift != 0 {
            shownPost = (shownPost + shift).wrapped(posts.count)
            let turn = shift.wrapped(pagerSlots)
            slots = Array(slots[turn...] + slots[..<turn])
            let renewed = shift > 0 ? (pagerSlots - shift)..<pagerSlots : 0..<(-shift)
            for index in renewed { slots[index].configuration = configuration(for: index) }
            placeSlots()
            scrollView.contentOffset.x -= CGFloat(shift) * width
        }
        state.round += 1
    }

    /// 小圆点跟着正显示的那个：翻过一半就算换了
    private func publishCurrent() {
        let width = scrollView.bounds.width
        guard width > 0, !posts.isEmpty else { return }
        let slot = Int((scrollView.contentOffset.x / width).rounded())
        let current = (shownPost + slot - centerSlot).wrapped(posts.count)
        if state.current != current { state.current = current }
    }

    /// 各页按先后排开；读屏只读正中那页，换页用三指左右滑
    private func placeSlots() {
        let size = bounds.size
        for (index, slot) in slots.enumerated() {
            slot.frame = CGRect(x: CGFloat(index) * size.width, y: 0, width: size.width, height: size.height)
            slot.accessibilityElementsHidden = index != centerSlot
        }
    }

    private func configuration(for slot: Int) -> UIHostingConfiguration<PinnedPage, EmptyView> {
        let post = posts[(shownPost + slot - centerSlot).wrapped(posts.count)]
        let seen = marked.contains(post.id)
        let onOpenPost = onOpenPost
        return UIHostingConfiguration { PinnedPage(post: post, seen: seen) { onOpenPost(post) } }
            .margins(.all, 0)
    }

    /// 读屏三指往左滑看下一个、往右滑看上一个，念出是第几个
    private func accessibilityPage(_ direction: UIAccessibilityScrollDirection) -> Bool {
        let step = switch direction {
        case .left, .next: 1
        case .right, .previous: -1
        default: 0
        }
        guard step != 0 else { return false }
        let width = scrollView.bounds.width
        guard slide == nil, width > 0, !posts.isEmpty else { return true }
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x + CGFloat(step) * width, y: 0), animated: true)
        let shown = (shownPost + step).wrapped(posts.count)
        UIAccessibility.post(notification: .pageScrolled, argument: "第 \(shown + 1) 个，共 \(posts.count) 个")
        return true
    }
}

/// 自动换下一个的那次滑动：从哪滑到哪，什么时候开始
private struct Slide {
    let from: CGFloat
    let to: CGFloat
    let start: CFTimeInterval
}

/// 屏幕刷新先叫到这里再转给翻页：CADisplayLink 一直抓着它的目标，不能让它直接抓着翻页
private final class FrameTarget: NSObject {
    private weak var pager: PinnedPagerView?

    init(_ pager: PinnedPagerView) {
        self.pager = pager
    }

    @objc func tick(_ link: CADisplayLink) {
        pager?.step(link)
    }
}

/// 读屏三指左右滑时交给 onAccessibilityScroll，由翻页自己换页
private final class PagerScrollView: UIScrollView {
    var onAccessibilityScroll: ((UIAccessibilityScrollDirection) -> Bool)?

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        onAccessibilityScroll?(direction) ?? super.accessibilityScroll(direction)
    }
}

/// 轮播里的一页：一条置顶，点一下打开这个帖子
private struct PinnedPage: View {
    let post: PostSummary
    let seen: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) { PinnedContent(post: post, seen: seen, bottom: 7) }
            .buttonStyle(.highlight)
    }
}

extension Int {
    /// 绕回 0..<count 里，负数也一样
    fileprivate func wrapped(_ count: Int) -> Int {
        (self % count + count) % count
    }
}
