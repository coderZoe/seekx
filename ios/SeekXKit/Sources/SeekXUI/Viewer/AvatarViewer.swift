import SeekXCore
import SwiftUI

/// 大头像占屏幕短边的比例：站点上传的头像只存了 100×100，放得太大会糊
private let viewShare: CGFloat = 0.5

/// 往下拖过屏幕高度的这么多，或者松手时往下的速度超过这么多（点每秒），就关掉；和看大图一样
private let dismissShare: CGFloat = 0.15
private let dismissSpeed: CGFloat = 800

/// 看一个人的大头像，放在 `.modal` 里：黑底上居中一张方图，最大占屏幕短边的一半，不能缩放；点任意处或往下拖关掉，长按问要不要存进相册
public struct AvatarViewer: View {
    private let uid: Int
    /// 往下拖了多远
    @State private var dragged: CGFloat = 0
    @State private var saving: String?
    @State private var presses = 0
    @State private var toasts = ToastState()
    @Environment(ModalPresentation.self) private var modal

    public init(uid: Int) {
        self.uid = uid
    }

    public var body: some View {
        GeometryReader { proxy in
            let screen = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            let progress = min(dragged / max(screen, 1), 1)
            ZStack {
                Rectangle()
                    .fill(Theme.viewerBackdrop)
                    .opacity(1 - progress)
                    .ignoresSafeArea()
                SiteImage(url: NodeSeek.avatarUrl(uid))
                    .frame(width: min(proxy.size.width, proxy.size.height) * viewShare, height: min(proxy.size.width, proxy.size.height) * viewShare)
                    .offset(y: dragged)
                    .accessibilityLabel("头像")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { modal.dismiss() }
            .onLongPressGesture {
                presses += 1
                saving = NodeSeek.avatarUrl(uid)
            }
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { dragged = max($0.translation.height, 0) }
                    .onEnded { value in
                        if value.velocity.height > dismissSpeed || dragged > screen * dismissShare {
                            modal.dismiss()
                        } else {
                            withAnimation(.spring(duration: 0.3)) { dragged = 0 }
                        }
                    }
            )
        }
        .overlay { ToastHost(toasts) }
        .opacity(modal.isShown ? 1 : 0)
        .statusBarHidden()
        .accessibilityAction(.escape) { modal.dismiss() }
        .sensoryFeedback(Haptic.longPress, trigger: presses)
        .photoSaving($saving, toasts: toasts)
    }
}
