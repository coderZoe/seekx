import Combine
import SwiftUI
import UIKit

/// 盖在页面上面、铺满屏幕的一层，对话框、底部面板、看大图、用户卡片都放在它里面。
/// 由 UIKit 以"盖在全屏之上"的方式盖到所有页面和栏的上面，从当时最上面的那一层弹出，挂在下面的（app 最外层的验证卡片、用户卡片）也盖在已经盖着的那层上面：
/// 不用系统的出现动画，底色透明，后面的页面照样看得见；
/// 出现和收起由里面的内容自己画（`ModalPresentation`）。这一层是另一个 UIKit 页面，弹出它的页面的环境不会自己带进来，
/// 这一层要用的（取图）由弹出它的地方读出来交给它；不整套照搬：整套环境里带着读屏的设置，这一层会从读屏里消失。
/// 不用 SwiftUI 的全屏盖层加透明底：iPadOS 17 上那种盖层里再挂一层盖层，app 每一帧都在重新排版，卡死
extension View {
    /// isPresented 变成 true 时盖上这一层；里面要关时调 `ModalPresentation.dismiss`，先播完收起的动画再把 isPresented 改回 false，
    /// 这一层真正撤下以后才做 dismiss 交来的事。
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
@MainActor
public final class ModalPresentation: ObservableObject {
    /// 这一层现在该是出现的样子还是收起的样子
    @Published public private(set) var isShown = false
    /// 正在收起：这时不再接受点按
    @Published private(set) var isClosing = false
    /// 这一层真正撤下以后要做的事
    private var afterClose: (() -> Void)?
    private var closed = false
    /// 去掉这一层，参数是这一层撤下以后要做的事
    private let close: ((() -> Void)?) -> Void
    private let enter: Animation
    private let exit: Animation

    init(close: @escaping ((() -> Void)?) -> Void, enter: Animation, exit: Animation) {
        self.close = close
        self.enter = enter
        self.exit = exit
    }

    func appear() {
        withAnimation(enter) { isShown = true }
    }

    /// 收起这一层：先播收起的动画，播完去掉这一层，这一层真正撤下以后再调 then。收起途中再调也不理。
    /// then 常常是盖上另一层（菜单项打开面板），两层的切换不能撞在一起：撞上时后盖上的那层里输入框拿不到焦点
    public func dismiss(then: (() -> Void)? = nil) {
        guard !isClosing else { return }
        isClosing = true
        afterClose = then
        withAnimation(exit) { isShown = false }
    }

    /// 收起的动画播完了：`ModalRoot` 里那个随这一层一起撤下的标记真的撤下了
    fileprivate func exitFinished() {
        guard isClosing, !closed else { return }
        closed = true
        close(afterClose)
    }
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
    @Environment(\.siteImage) private var siteImage
    @Environment(\.siteImageFile) private var siteImageFile
    @Environment(\.siteImageVersions) private var siteImageVersions

    func body(content: Content) -> some View {
        content.background {
            ModalHost(isPresented: $isPresented, images: ModalImages(load: siteImage, file: siteImageFile, versions: siteImageVersions), enter: enter, exit: exit, layer: layer)
                // 不参与点按判断：iOS 17 的 SwiftUI 会把点在前面按钮上的点按判给垫在后面的 UIKit 子页面，按钮就点不动
                .allowsHitTesting(false)
        }
    }
}

/// 挂在弹出这一层的页面里、看不见的一个子页面，由它把这一层盖上、撤下
private struct ModalHost<Layer: View>: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let images: ModalImages
    let enter: Animation
    let exit: Animation
    let layer: () -> Layer

    func makeUIViewController(context: Context) -> ModalHostController<Layer> {
        ModalHostController()
    }

    func updateUIViewController(_ controller: ModalHostController<Layer>, context: Context) {
        let isPresented = $isPresented
        controller.onClosed = { isPresented.wrappedValue = false }
        if isPresented.wrappedValue {
            controller.show(ModalScene(images: images, enter: enter, exit: exit, close: { [weak controller] then in controller?.close(then: then) }, layer: layer))
        } else {
            controller.hide()
        }
    }

    static func dismantleUIViewController(_ controller: ModalHostController<Layer>, coordinator: ()) {
        controller.hide()
    }
}

/// 盖上、撤下这一层的子页面：这一层是一个透明底、盖在全屏之上的 UIKit 页面，里面画 SwiftUI 的内容
private final class ModalHostController<Layer: View>: UIViewController {
    /// 这一层自己要收起时，告诉外面把 isPresented 改回 false
    var onClosed: () -> Void = {}
    /// 盖着的那一层，没盖时为 nil
    private var layer: UIHostingController<ModalScene<Layer>>?
    /// 上一层正在撤下，撤完之前系统不让再往上盖
    private var leaving = false
    /// 要盖上时还盖不了（页面还没出现，或者上一层还没撤完），能盖了再盖
    private var waiting: ModalScene<Layer>?
    /// 这一层撤下以后要做的事
    private var afterClose: (() -> Void)?

    /// 写明普通的 deinit：Xcode 26 的编译器在最低支持 iOS 16 时，优化泛型类自动生成的 deinit 会崩溃，正式版编不出来
    deinit {}

    override func loadView() {
        view = UIView()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        showWaiting()
    }

    private func showWaiting() {
        guard let waiting else { return }
        self.waiting = nil
        show(waiting)
    }

    /// 盖上这一层，已经盖着时换成新的内容
    func show(_ scene: ModalScene<Layer>) {
        if let layer {
            layer.rootView = scene
            return
        }
        guard view.window != nil, !leaving else {
            waiting = scene
            return
        }
        let host = UIHostingController(rootView: scene)
        host.modalPresentationStyle = .overFullScreen
        // 看大图这类黑底的一层要藏起状态栏，由这一层说了算
        host.modalPresentationCapturesStatusBarAppearance = true
        host.view.backgroundColor = .clear
        layer = host
        topmost.present(host, animated: false)
        // 盖着时下面的页面（或下面那一层）读屏摸不到；再往上盖的一层、系统的分享面板都在它上面，照样读得到
        host.presentingViewController?.view.accessibilityElementsHidden = true
    }

    /// 撤下这一层（连同它上面又盖着的），撤下以后做收起时交来的事
    func hide() {
        waiting = nil
        guard let layer else { return }
        self.layer = nil
        let afterClose = afterClose
        self.afterClose = nil
        // 它下面的那一层先撤下时，UIKit 已经连它一起撤掉了
        guard let below = layer.presentingViewController else {
            afterClose?()
            return
        }
        below.view.accessibilityElementsHidden = false
        leaving = true
        layer.dismiss(animated: false) {
            self.leaving = false
            afterClose?()
            self.showWaiting()
        }
    }

    /// 现在盖在最上面的页面：UIKit 只让它再往上弹，下面已经盖着一层时从这里弹不出来。
    /// `presentedViewController` 连上层页面弹出的也算，一层层往上找到头；什么都没盖着时就是这个子页面自己
    private var topmost: UIViewController {
        var top: UIViewController = self
        while let next = top.presentedViewController { top = next }
        return top
    }

    /// 这一层的收起动画播完了：记下撤下以后要做的事，让外面把 isPresented 改回 false，随后撤下
    func close(then: (() -> Void)?) {
        afterClose = then
        onClosed()
    }
}

/// 弹出这一层的页面里取图片的办法，带进这一层（头像、正文图片、看大图存原图都要用）
private struct ModalImages {
    let load: @MainActor @Sendable (String, Int?) async -> LoadedImage?
    let file: @MainActor @Sendable (String) async -> Data?
    let versions: [String: Int]
}

/// 这一层 UIKit 页面里的根：带上取图片的办法，底字色和 app 最外层一样
private struct ModalScene<Layer: View>: View {
    let images: ModalImages
    let enter: Animation
    let exit: Animation
    let close: ((() -> Void)?) -> Void
    let layer: () -> Layer

    var body: some View {
        ModalRoot(presentation: ModalPresentation(close: close, enter: enter, exit: exit), content: layer)
            .environment(\.siteImage, images.load)
            .environment(\.siteImageFile, images.file)
            .environment(\.siteImageVersions, images.versions)
            .foregroundStyle(Theme.onSurface)
    }
}

private struct ModalRoot<Content: View>: View {
    @StateObject private var presentation: ModalPresentation
    private let content: () -> Content

    init(presentation: @autoclosure @escaping () -> ModalPresentation, content: @escaping () -> Content) {
        _presentation = StateObject(wrappedValue: presentation())
        self.content = content
    }

    var body: some View {
        ZStack {
            content()
            if presentation.isShown {
                // 看不见的标记：和里面的内容一起随收起的动画撤下，它真的撤下了，收起的动画就播完了
                Color.clear
                    .frame(width: 0, height: 0)
                    .transition(.opacity)
                    .onDisappear(perform: presentation.exitFinished)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environmentObject(presentation)
        .allowsHitTesting(!presentation.isClosing)
        .onAppear { presentation.appear() }
    }
}
