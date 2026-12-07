import SwiftUI

/// 盖在页面上面、铺满屏幕的一层，对话框、底部面板、看大图、用户卡片都放在它里面。
/// 用系统的全屏盖层把它放到所有页面和栏的上面，系统的出现动画和底色都关掉，出现和收起由里面的内容自己画（`ModalPresentation`）
extension View {
    /// isPresented 变成 true 时盖上这一层；里面要关时调 `ModalPresentation.dismiss`，先播完收起的动画再把 isPresented 改回 false。
    /// 外面直接把 isPresented 改成 false 时这一层立刻去掉，不播动画
    public func modal<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        modal(isPresented: isPresented, enter: ModalMotion.enter, exit: ModalMotion.exit, content: content)
    }

    /// 出现、收起用 enter、exit 这两种快慢的一层，比如菜单比对话框出得快
    func modal<Content: View>(isPresented: Binding<Bool>, enter: Animation, exit: Animation, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(ModalModifier(isPresented: isPresented, enter: enter, exit: exit, layer: content))
    }

    /// item 不为 nil 时盖上这一层，内容按 item 画；关掉时 item 改回 nil
    public func modal<Item, Content: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        let shown = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modal(isPresented: shown) {
            if let value = item.wrappedValue {
                content(value)
            }
        }
    }
}

/// 一层盖层出现、收起的进度：里面的每块内容按 isShown 画出来，收起时等它们的动画都播完再真的去掉这一层
@MainActor @Observable
public final class ModalPresentation {
    /// 这一层现在该是出现的样子还是收起的样子
    public private(set) var isShown = false
    private var closing = false
    private let close: () -> Void
    private let enter: Animation
    private let exit: Animation

    init(close: @escaping () -> Void, enter: Animation, exit: Animation) {
        self.close = close
        self.enter = enter
        self.exit = exit
    }

    func appear() {
        withAnimation(enter) { isShown = true }
    }

    /// 收起这一层：先播收起的动画，播完再调 then、再去掉这一层。收起途中再调也不理
    public func dismiss(then: (() -> Void)? = nil) {
        guard !closing else { return }
        closing = true
        withAnimation(exit, completionCriteria: .removed) {
            isShown = false
        } completion: { [close] in
            // 先去掉这一层再做事：要做的事可能是盖上另一层
            close()
            then?()
        }
    }

    /// 正在收起：这时不再接受点按
    var isClosing: Bool { closing }
}

/// 盖层里的几种出现和收起：都是 0.2 秒，出现时先快后慢，收起时先慢后快
public enum ModalMotion {
    public static let enter = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.2)
    public static let exit = Animation.timingCurve(0.4, 0, 1, 1, duration: 0.2)

    /// 浮着的卡片出现时从多大缩回原大小
    static let cardFromScale: CGFloat = 1.08

    /// 浮着的卡片：淡入并从稍大一点缩回原大小，收起时只淡出
    public static let card = AnyTransition.asymmetric(insertion: .opacity.combined(with: .scale(scale: cardFromScale)), removal: .opacity)

    /// 贴着底边的面板：从底下滑上来，收起时滑回去
    public static let sheet = AnyTransition.move(edge: .bottom)
}

private struct ModalModifier<Layer: View>: ViewModifier {
    @Binding var isPresented: Bool
    let enter: Animation
    let exit: Animation
    let layer: () -> Layer
    @State private var covered = false

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $covered) {
                ModalRoot(presentation: ModalPresentation(close: { set(false) }, enter: enter, exit: exit), content: layer)
                    .presentationBackground(.clear)
            }
            .onChange(of: isPresented, initial: true) { _, shown in
                // 系统的全屏盖层自己会从底下滑上来，关掉它的动画，由里面的内容自己出现
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { covered = shown }
            }
    }

    private func set(_ shown: Bool) {
        var instant = Transaction()
        instant.disablesAnimations = true
        withTransaction(instant) {
            isPresented = shown
            covered = shown
        }
    }
}

private struct ModalRoot<Content: View>: View {
    @State private var presentation: ModalPresentation
    private let content: () -> Content

    init(presentation: @autoclosure @escaping () -> ModalPresentation, content: @escaping () -> Content) {
        _presentation = State(wrappedValue: presentation())
        self.content = content
    }

    var body: some View {
        ZStack {
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(presentation)
        .allowsHitTesting(!presentation.isClosing)
        .onAppear { presentation.appear() }
    }
}
