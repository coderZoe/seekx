import SwiftUI
import UIKit

/// 一块 SwiftUI 内容上的拖动，放在这一块的 background 里，大小就是这一块的大小。
/// 用 UIKit 的拖动手势，挂在这一块所在页面的根视图上，只认手指落在这一块里、主要朝 axis 方向的拖动；开始拖了，手指下的按钮不再算点。
/// 和别的手势谁先：从屏幕边缘往里滑的系统手势（滑动返回）先认；这一块里面能朝同一方向滚的滚动区域先滚；
/// 包着这一块的滚动区域（比如列表上下滚）等这里先认方向，朝 axis 拖归这里，别的方向归滚动区域
struct DragTracker: UIViewRepresentable {
    let axis: Axis
    var enabled = true
    /// 开始拖了
    let onBegan: () -> Void
    /// 拖着：手指从开始拖的地方沿 axis 走了多远，往右、往下是正
    let onChanged: (CGFloat) -> Void
    /// 松手：手指离开时沿 axis 的速度（点每秒），往右、往下是正；被系统打断时是 0
    let onEnded: (CGFloat) -> Void

    func makeUIView(context: Context) -> DragTrackerView {
        DragTrackerView()
    }

    func updateUIView(_ view: DragTrackerView, context: Context) {
        view.axis = axis
        view.enabled = enabled
        view.onBegan = onBegan
        view.onChanged = onChanged
        view.onEnded = onEnded
    }

    static func dismantleUIView(_ view: DragTrackerView, coordinator: ()) {
        view.detach()
    }
}

final class DragTrackerView: UIView, UIGestureRecognizerDelegate {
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
        super.init(frame: .zero)
        // 自己不接触摸，点按照样落到这一块的内容上；手势挂在页面的根视图上
        isUserInteractionEnabled = false
        pan.addTarget(self, action: #selector(panned))
        pan.delegate = self
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        detach()
        if window != nil { pageRoot?.addGestureRecognizer(pan) }
    }

    /// 摘下手势；正拖着时当作被打断，内容照样停到该停的地方
    func detach() {
        if pan.state == .began || pan.state == .changed { onEnded(0) }
        pan.view?.removeGestureRecognizer(pan)
    }

    /// 这一块所在页面的根视图：往上找第一个由页面（UIViewController）管着的视图。盖在上面的另一层是另一个页面，那里的触摸到不了这里
    private var pageRoot: UIView? {
        var view = superview
        while let current = view, !(current.next is UIViewController) { view = current.superview }
        return view
    }

    @objc private func panned() {
        let moved = along(pan.translation(in: self))
        switch pan.state {
        case .began:
            start = moved
            onBegan()
        case .changed:
            onChanged(moved - start)
        case .ended:
            onEnded(along(pan.velocity(in: self)))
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
        let point = touch.location(in: self)
        guard enabled, bounds.contains(point) else { return false }
        touchDown = point
        return true
    }

    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === pan else { return super.gestureRecognizerShouldBegin(recognizer) }
        // 手势量的移动从它认出拖动的那一点重新算起，这时几乎是 0，方向要看手指从按下以来实际走的
        let point = pan.location(in: self)
        let across = abs(point.x - touchDown.x)
        let down = abs(point.y - touchDown.y)
        return axis == .horizontal ? across > down : down > across
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        if other is UIScreenEdgePanGestureRecognizer { return true }
        guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer, !isDescendant(of: scroll) else { return false }
        return scroll.convert(scroll.bounds, to: self).intersects(bounds) && scrolls(scroll)
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer else { return false }
        return isDescendant(of: scroll)
    }

    /// scroll 能沿 axis 滚：内容放不下，或者放得下也要回弹
    private func scrolls(_ scroll: UIScrollView) -> Bool {
        guard scroll.isScrollEnabled else { return false }
        return axis == .horizontal
            ? scroll.alwaysBounceHorizontal || scroll.contentSize.width > scroll.bounds.width
            : scroll.alwaysBounceVertical || scroll.contentSize.height > scroll.bounds.height
    }
}
