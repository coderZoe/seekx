import SeekXData
import SeekXUI
import SwiftUI
import WebKit

private let spinnerSize: CGFloat = 28
private let blockedIcon: CGFloat = 48
/// 网页连不上站点时给用户看的说明
private let needsProxy = "网页只照手机的网络连，请在手机上开代理后再试"

/// 站点的网页，在网页中登录和注册用，从下面升起盖住登录页：顶上是这一页叫什么和"关闭"，下面是站点的网页由用户自己操作；
/// 登录成功后调一次 onLoggedIn；网页意外退出时换一个新的页面从头开始。uid 是要重新登录的手机上记着的账号，不是时为 nil。网页只照手机的网络连时（直连；iOS 17 之前走 App 代理），
/// 打开前先问一次连不连得上站点（`webSignInReachable`），连不上就说明要在手机上开代理，不让网页干等；
/// 网页没加载出来时说明原因
struct LoginWebPage: View {
    let forum: Forum
    let way: WebSignIn
    let uid: Int?
    let onLoggedIn: () -> Void
    @EnvironmentObject private var modal: ModalPresentation
    @State private var generation = 0
    @State private var state = PageState.checking

    var body: some View {
        ZStack {
            if modal.isShown {
                VStack(spacing: 0) {
                    HStack {
                        Text(way == .register ? "注册" : "在网页中登录").textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
                        Spacer()
                        PlainTextButton("关闭") { modal.dismiss() }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    switch state {
                    case .checking:
                        ArcSpinner(size: spinnerSize).frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .blocked(let reason):
                        PagesBlocked(reason: reason)
                    case .open:
                        SitePage(
                            forum: forum, way: way, uid: uid,
                            onLoggedIn: { modal.dismiss(then: onLoggedIn) },
                            onFailed: { state = .blocked($0) },
                            onGone: { generation += 1 }
                        )
                        .id(generation)
                    }
                }
                .background(Theme.surface)
                .transition(ModalMotion.sheet)
            }
        }
        .task { state = await forum.login.webSignInReachable() ? .open : .blocked(needsProxy) }
    }
}

/// 站点的网页能不能打开：正在问，能打开，打不开（给用户看的原因）
private enum PageState {
    case checking, open, blocked(String)
}

/// 站点的网页打不开：页面中间说明原因
private struct PagesBlocked: View {
    let reason: String

    var body: some View {
        VStack(spacing: 0) {
            Image(decorative: "publicOff", bundle: .module).sized(blockedIcon).foregroundStyle(Theme.outline)
            Text("打不开站点的网页").textStyle(.titleMedium).fontWeight(.semibold).foregroundStyle(Theme.onSurface).padding(.top, 12)
            Text(reason).textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant).padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 站点的登录或注册网页，放进界面时打开，拿走时销毁
private struct SitePage: UIViewRepresentable {
    let forum: Forum
    let way: WebSignIn
    let uid: Int?
    let onLoggedIn: () -> Void
    let onFailed: (String) -> Void
    let onGone: () -> Void

    func makeCoordinator() -> Holder { Holder() }

    func makeUIView(context: Context) -> WKWebView {
        let page = forum.login.openWebSignIn(way, uid: uid, onLoggedIn: onLoggedIn, onFailed: onFailed, onGone: onGone)
        context.coordinator.page = page
        return page.view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: Holder) {
        coordinator.page?.destroy()
    }

    /// 拿着这一页，拿走时销毁
    final class Holder {
        var page: WebSignInPage?
    }
}
