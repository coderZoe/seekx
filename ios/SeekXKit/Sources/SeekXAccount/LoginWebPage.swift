import SeekXData
import SeekXUI
import SwiftUI
import WebKit

/// 站点的网页，在网页中登录和注册用，从下面升起盖住登录页：顶上是这一页叫什么和"关闭"，下面是站点的网页由用户自己操作；
/// 登录成功后调一次 onLoggedIn；网页意外退出时换一个新的页面从头开始
struct LoginWebPage: View {
    let forum: Forum
    let way: WebSignIn
    let onLoggedIn: () -> Void
    @Environment(ModalPresentation.self) private var modal
    @State private var generation = 0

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
                    SitePage(forum: forum, way: way, onLoggedIn: { modal.dismiss(then: onLoggedIn) }, onGone: { generation += 1 })
                        .id(generation)
                }
                .background(Theme.surface)
                .transition(ModalMotion.sheet)
            }
        }
    }
}

/// 站点的登录或注册网页，放进界面时打开，拿走时销毁
private struct SitePage: UIViewRepresentable {
    let forum: Forum
    let way: WebSignIn
    let onLoggedIn: () -> Void
    let onGone: () -> Void

    func makeCoordinator() -> Holder { Holder() }

    func makeUIView(context: Context) -> WKWebView {
        let page = forum.login.openWebSignIn(way, onLoggedIn: onLoggedIn, onGone: onGone)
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
