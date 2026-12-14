import SwiftUI
import UIKit

extension View {
    /// 这一块上的拖动：用 UIKit 的拖动手势，挂在这一块所在页面的视图上，只认手指落在这一块里、主要朝 axis 方向的拖动；开始拖了，手指下的按钮不再算点。
    /// 和别的手势谁先：从屏幕边缘往里滑的系统手势（滑动返回）先认；这一块里面能朝同一方向滚的滚动区域先滚；
    /// 包着这一块的滚动区域（比如列表上下滚）等这里先认方向，朝 axis 拖归这里，别的方向归滚动区域。
    /// onBegan：开始拖了；onChanged：拖着，手指从开始拖的地方沿 axis 走了多远；onEnded：松手时沿 axis 的速度（点每秒），被系统打断时是 0。往右、往下是正
    func dragTracker(
        axis: Axis,
        enabled: Bool = true,
        onBegan: @escaping () -> Void,
        onChanged: @escaping (CGFloat) -> Void,
        onEnded: @escaping (CGFloat) -> Void
    ) -> some View {
        background {
            DragTracker(axis: axis, enabled: enabled, onBegan: onBegan, onChanged: onChanged, onEnded: onEnded)
                // 不参与点按判断：iOS 17 的 SwiftUI 会把点在前面按钮上的点按判给垫在后面的 UIKit 子页面，按钮就点不动
                .allowsHitTesting(false)
        }
    }
}

/// 垫在这一块后面、看不见的一个子页面，大小就是这一块的大小，由它把拖动手势挂到页面的视图上
private struct DragTracker: UIViewControllerRepresentable {
    let axis: Axis
    let enabled: Bool
    let onBegan: () -> Void
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void

    func makeUIViewController(context: Context) -> DragTrackerController {
        DragTrackerController()
    }

    func updateUIViewController(_ controller: DragTrackerController, context: Context) {
        controller.axis = axis
        controller.enabled = enabled
        controller.onBegan = onBegan
        controller.onChanged = onChanged
        controller.onEnded = onEnded
    }

    static func dismantleUIViewController(_ controller: DragTrackerController, coordinator: ()) {
        controller.detach()
    }
}

/// SwiftUI 把它作为子页面挂在这一块所在的页面下面，手势就挂在那个页面的视图上：这一块上的触摸都经过那里；
/// 盖在上面的另一层是另一个页面，那里的触摸到不了这里
private final class DragTrackerController: UIViewController, UIGestureRecognizerDelegate {
    var axis = Axis.horizontal
    var enabled = true
    var onBegan: () -> Void = {}
    var onChanged: (CGFloat) -> Void = { _ in }
    var onEnded: (CGFloat) -> Void = { _ in }
    private let pan = UIPanGestureRecognizer()
    /// 手指按下的地方：认出拖动时看手指从这里往哪个方向走了
    private var touchDown = CGPoint.zero
    /// 认出拖动那一刻手势量出的移动，之后从这里算起，内容不会一下子跳过去
    private var start: CGFloat = 0

    init() {
        super.init(nibName: nil, bundle: nil)
        pan.addTarget(self, action: #selector(panned))
        pan.delegate = self
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = UIView()
        // 自己不接触摸，点按照样落到这一块的内容上
        view.isUserInteractionEnabled = false
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        detach()
        parent?.view.addGestureRecognizer(pan)
    }

    /// 摘下手势；正拖着时当作被打断，内容照样停到该停的地方
    func detach() {
        if pan.state == .began || pan.state == .changed { onEnded(0) }
        pan.view?.removeGestureRecognizer(pan)
    }

    @objc private func panned() {
        let moved = along(pan.translation(in: view))
        switch pan.state {
        case .began:
            start = moved
            onBegan()
        case .changed:
            onChanged(moved - start)
        case .ended:
            onEnded(along(pan.velocity(in: view)))
        case .cancelled, .failed:
            onEnded(0)
        default:
            break
        }
    }

    private func along(_ point: CGPoint) -> CGFloat {
        axis == .horizontal ? point.x : point.y
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let point = touch.location(in: view)
        guard enabled, view.bounds.contains(point) else { return false }
        touchDown = point
        return true
    }

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        // 手势自己量的移动从它认出拖动的那一点算起，这时几乎是 0，方向要看手指从按下以来实际走的
        let point = pan.location(in: view)
        let across = abs(point.x - touchDown.x)
        let down = abs(point.y - touchDown.y)
        return axis == .horizontal ? across > down : down > across
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        if other is UIScreenEdgePanGestureRecognizer { return true }
        guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer, !view.isDescendant(of: scroll) else { return false }
        return scroll.convert(scroll.bounds, to: view).intersects(view.bounds) && scrolls(scroll)
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer else { return false }
        return view.isDescendant(of: scroll)
    }

    /// scroll 能沿 axis 滚：内容放不下，或者放得下也要回弹
    private func scrolls(_ scroll: UIScrollView) -> Bool {
        guard scroll.isScrollEnabled else { return false }
        return axis == .horizontal
            ? scroll.alwaysBounceHorizontal || scroll.contentSize.width > scroll.bounds.width
            : scroll.alwaysBounceVertical || scroll.contentSize.height > scroll.bounds.height
    }
}
