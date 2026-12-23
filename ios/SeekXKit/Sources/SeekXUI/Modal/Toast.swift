import Combine
import SwiftUI

/// 一条提示：一句只占一行的话；undo 不为 nil 时后面带"撤销"，点了调它
public struct Toast: Identifiable {
    /// 提示前面的图标：做成了是勾，没做成是感叹号，只是告诉一声的不带图标
    enum Kind { case done, failed, hint }

    public let id = UUID()
    let text: String
    let kind: Kind
    let undo: (() -> Void)?

    public static func done(_ text: String, undo: (() -> Void)? = nil) -> Toast { Toast(text: text, kind: .done, undo: undo) }
    public static func failed(_ text: String) -> Toast { Toast(text: text, kind: .failed, undo: nil) }
    public static func hint(_ text: String) -> Toast { Toast(text: text, kind: .hint, undo: nil) }
}

/// 一个页面的提示：同一时间只显示一条，新的直接顶掉还在显示的那条，被顶掉的不能再撤销
@MainActor
public final class ToastState: ObservableObject {
    @Published public private(set) var current: Toast?

    public init() {}

    public func show(_ toast: Toast) {
        current = toast
    }

    /// toast 还显示着
    func isShowing(_ toast: Toast) -> Bool {
        current?.id == toast.id
    }

    func dismiss(_ toast: Toast) {
        if isShowing(toast) { current = nil }
    }
}

extension EnvironmentValues {
    /// 不属于哪一页的提示（比如登录刚失效），由 app 最外层只交给最前面的那一页，显示在那一页自己的提示位置上
    @Entry public var appToasts: ToastState?
}

/// 胶囊离下面挨着的东西多远：底部栏、输入栏、键盘
private let pillMargin: CGFloat = 12

/// 下面只有屏幕底边（底部横条）时离它多远，底下空着时不贴在最下面
private let edgeGap: CGFloat = 48

private let enterAnimation = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.26)
private let exitAnimation = Animation.timingCurve(0.4, 0, 0.2, 1, duration: 0.2)

/// 放在哪里就在哪里底部居中的提示，碰到键盘时挪到它上面：下面挨着底部栏、输入栏、键盘时离它 12，只挨着屏幕底边时离它 48。
/// 过一会儿自己收起，开着读屏时念出来。页面自己没有提示时，显示 app 最外层的（`appToasts`）
public struct ToastHost: View {
    private let state: ToastState
    @Environment(\.appToasts) private var appToasts

    public init(_ state: ToastState) {
        self.state = state
    }

    public var body: some View {
        ToastLayer(page: state, app: appToasts ?? state)
    }
}

/// 提示显示出来的那一层：page 是这一页的提示，app 是 app 最外层的（没交给这一页时就是 page），这一页自己没有提示时显示 app 的
private struct ToastLayer: View {
    @ObservedObject var page: ToastState
    @ObservedObject var app: ToastState
    @State private var keyboardShown = false

    var body: some View {
        let owner = page.current == nil && app.current != nil ? app : page
        GeometryReader { proxy in
            let atEdge = !keyboardShown && proxy.safeAreaInsets.bottom > 0
            ZStack(alignment: .bottom) {
                if let toast = owner.current {
                    ToastPill(toast: toast) {
                        toast.undo?()
                        owner.dismiss(toast)
                    }
                    .id(toast.id)
                    .transition(.asymmetric(insertion: Self.rise.animation(enterAnimation), removal: Self.rise.animation(exitAnimation)))
                    .task(id: toast.id) {
                        UIAccessibility.post(notification: .announcement, argument: toast.text)
                        try? await Task.sleep(for: toast.undo == nil ? toastDuration : toastUndoDuration)
                        // 这里先撤下时不收起，由接着显示它的地方计时
                        guard !Task.isCancelled else { return }
                        owner.dismiss(toast)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, atEdge ? edgeGap - pillMargin : 0)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardShown = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardShown = false }
    }

    /// 淡入并从下面升上来半个自己的高度，收起时反过来
    private static let rise = AnyTransition.modifier(active: Lowered(share: 1), identity: Lowered(share: 0)).combined(with: .opacity)
}

/// 往下挪开 share 个半身：0 在原位，1 往下挪开自己高度的一半
private struct Lowered: GeometryEffect {
    var share: CGFloat

    var animatableData: CGFloat {
        get { share }
        set { share = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 0, y: size.height / 2 * share))
    }
}

/// 胶囊本身：图标、一行字、"撤销"。宽度按内容来，最宽到屏幕边，字太长时省略，"撤销"始终留着；"撤销"能点的地方是胶囊的整个高度
private struct ToastPill: View {
    let toast: Toast
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            switch toast.kind {
            case .done: Image(icon: .checkCircle).sized(18).foregroundStyle(Theme.toastDone)
            case .failed: Image(icon: .error).sized(18).foregroundStyle(Theme.toastFailed)
            case .hint: EmptyView()
            }
            Text(toast.text)
                .textStyle(.bodyMedium)
                .lineLimit(1)
                .padding(.vertical, 10)
            if toast.undo != nil {
                Button(action: onUndo) {
                    Text("撤销")
                        .textStyle(.labelLarge)
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.toastAction)
                        .padding(10)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plainFade)
                .layoutPriority(1)
            }
        }
        .foregroundStyle(Theme.onToast)
        .padding(.leading, 16)
        .padding(.trailing, toast.undo == nil ? 16 : 6)
        .background(Theme.toastSurface, in: Capsule())
        .elevation(6)
        .padding(.horizontal, 24)
        .padding(.vertical, pillMargin)
        .accessibilityElement(children: .combine)
    }
}
