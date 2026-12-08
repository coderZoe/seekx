import SwiftUI

/// 闪一下：先亮着这么久，再这么久淡掉，合起来约 1 秒
private let flashHold: Duration = .milliseconds(350)
private let flashFade: Double = 0.65

/// 设置搜索要闪一下的那一行：title 是它的标题；round 是第几次要它闪，同一页里又搜到同一行时加一，再闪一次
public struct SettingFocusRequest: Equatable, Sendable {
    public let title: String
    public let round: Int

    public init(title: String, round: Int = 0) {
        self.title = title
        self.round = round
    }
}

extension EnvironmentValues {
    @Entry var settingFocus: SettingFocusRequest?
}

/// 设置行在滚动里的标记，按标题找到它滚过去
struct SettingRowID: Hashable {
    let title: String
}

extension View {
    /// 设置搜索点进这一页时：标题是 request.title 的那一行滚到看得见的地方，等这一页出现完了（推进来的动画结束）再闪一下
    /// （设置行自带，见 `settingFocusTarget`）；proxy 是这一页滚动用的，request 为 nil 时什么也不做
    public func settingFocus(_ request: SettingFocusRequest?, proxy: ScrollViewProxy) -> some View {
        modifier(SettingFocusSource(request: request, proxy: proxy))
    }

    /// 设置行自己带着：`settingFocus(_:proxy:)` 要的是标题为 title 的这一行时，主色淡底亮一下再淡掉。
    /// 每一次请求只闪一次，闪完才算闪过：从后面的页面回来时已经闪过，不再闪
    public func settingFocusTarget(_ title: String) -> some View {
        modifier(SettingFocusTarget(title: title))
    }
}

/// 把要闪的那一行交给这一页里的设置行：这一页出现完了才交出去，闪的时候页面已经停稳
private struct SettingFocusSource: ViewModifier {
    let request: SettingFocusRequest?
    let proxy: ScrollViewProxy
    @State private var presented = false

    func body(content: Content) -> some View {
        content
            .environment(\.settingFocus, presented ? request : nil)
            .background { PresentationWatch { presented = true } }
            .onChange(of: request, initial: true) { _, request in
                if let request { proxy.scrollTo(SettingRowID(title: request.title), anchor: .center) }
            }
    }
}

/// 所在的页面出现完了（推进来、盖上来的动画结束）时调 onPresented，只调一次
private struct PresentationWatch: UIViewControllerRepresentable {
    let onPresented: () -> Void

    func makeUIViewController(context: Context) -> PresentationWatchController {
        PresentationWatchController(onPresented: onPresented)
    }

    func updateUIViewController(_ controller: PresentationWatchController, context: Context) {}
}

private final class PresentationWatchController: UIViewController {
    private let onPresented: () -> Void
    private var presented = false

    init(onPresented: @escaping () -> Void) {
        self.onPresented = onPresented
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func loadView() {
        view = UIView()
        view.isUserInteractionEnabled = false
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !presented else { return }
        presented = true
        onPresented()
    }
}

private struct SettingFocusTarget: ViewModifier {
    let title: String
    @Environment(\.settingFocus) private var request
    @State private var glow = 0.0
    @State private var flashedRound: Int?

    func body(content: Content) -> some View {
        content
            .background { Rectangle().fill(Theme.settingFlash).opacity(glow) }
            .id(SettingRowID(title: title))
            .task(id: request) {
                guard let request, request.title == title, request.round != flashedRound else { return }
                glow = 1
                do {
                    try await Task.sleep(for: flashHold)
                } catch {
                    glow = 0
                    return
                }
                withAnimation(.easeOut(duration: flashFade)) { glow = 0 }
                flashedRound = request.round
            }
    }
}
