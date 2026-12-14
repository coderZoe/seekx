import SwiftUI
import UIKit

extension View {
    /// 所在的页面出现完了（推进来、盖上来的动画结束）时做 action，只做一次。
    /// 页面或盖层还在出现的途中，输入框拿不到焦点、弹不出键盘，要在这之后要焦点
    public func onPresented(_ action: @escaping () -> Void) -> some View {
        background {
            // 不参与点按判断：iOS 17 的 SwiftUI 会把点在前面按钮上的点按判给垫在后面的 UIKit 子页面，按钮就点不动
            PresentationWatch(onPresented: action).allowsHitTesting(false)
        }
    }
}

/// 跟着所在页面一起出现的一个看不见的子页面，系统告诉它出现完了时调 onPresented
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
