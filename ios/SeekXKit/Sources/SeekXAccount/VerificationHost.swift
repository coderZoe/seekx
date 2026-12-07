import SeekXData
import SeekXUI
import SwiftUI
import WebKit

private let widgetWidth: CGFloat = 320
private let widgetHeight: CGFloat = 90
private let fullPageHeight: CGFloat = 460
private let cardPadding: CGFloat = 16
private let cardRadius: CGFloat = 24

/// app 最外层：正在跑的验证页都挂在界面里、压在页面最底下看不见，网页照常运行；等了一会儿还没通过的那一页盖在当前页面上让用户点。
/// 放在页面内容的下面一层
public struct VerificationHost: View {
    private let verification: HumanVerification
    @State private var shown: ShownPage?

    public init(_ verification: HumanVerification) {
        self.verification = verification
    }

    public var body: some View {
        ZStack {
            ForEach(verification.attached.filter { $0 !== shown?.page }, id: \.view) { page in
                PageView(page: page).frame(width: widgetWidth, height: widgetHeight)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: verification.asking.map(\.view), initial: true) { _, _ in
            if shown == nil, let next = verification.asking.first { shown = ShownPage(page: next) }
        }
        .modal(item: closing) { shown in
            VerificationCard(page: shown.page, asked: verification.asking.contains { $0 === shown.page })
        }
    }

    /// 卡片收起：没通过就收起的（点了取消、点了外面）算用户取消
    private var closing: Binding<ShownPage?> {
        Binding {
            shown
        } set: { next in
            if next == nil, let page = shown?.page, page.status != .passed { verification.cancel(page) }
            shown = next
        }
    }
}

/// 盖在页面上的那一页
private struct ShownPage: Identifiable {
    let page: any VerificationPage
    var id: ObjectIdentifier { ObjectIdentifier(page) }
}

/// 盖在页面上的验证卡片：asked 变成 false（通过了）时收起；点取消、点外面都是取消
private struct VerificationCard: View {
    let page: any VerificationPage
    let asked: Bool
    @Environment(ModalPresentation.self) private var modal

    var body: some View {
        FloatingDialog {
            VStack(spacing: 0) {
                FitScroll { content }
                PlainTextButton("取消") { modal.dismiss() }
            }
            .padding(cardPadding)
            .frame(maxWidth: widgetWidth + cardPadding * 2)
            .background(Theme.groupedCard, in: RoundedRectangle(cornerRadius: cardRadius))
            .padding(cardPadding)
        }
        .onChange(of: asked) { _, asking in
            if !asking { modal.dismiss() }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            Text("人机验证").textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
            Text("如果出现勾选框，请点击完成").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant).padding(.top, 4)
            PageView(page: page)
                .frame(maxWidth: widgetWidth)
                .frame(height: page.status == .fullPage ? fullPageHeight : widgetHeight)
                .padding(.top, 12)
        }
    }
}

/// 验证页的网页；还没出验证框时转圈
private struct PageView: View {
    let page: any VerificationPage

    var body: some View {
        let pageShown = page.status == .widget || page.status == .fullPage
        ZStack {
            WebPage(view: page.view).opacity(pageShown ? 1 : 0)
            if !pageShown { Spinner() }
        }
    }
}

/// 把已经建好的网页放进界面。同一个网页会在几处之间搬（平时挂在最底下，要用户点时挪进卡片），
/// 每处各有一个容器，网页搬进来时从原来那处挪走；拆掉一处时网页已经搬走了就不动它
private struct WebPage: UIViewRepresentable {
    let view: WKWebView

    func makeUIView(context: Context) -> UIView {
        UIView()
    }

    func updateUIView(_ container: UIView, context: Context) {
        guard view.superview !== container else { return }
        view.frame = container.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(view)
    }

    static func dismantleUIView(_ container: UIView, coordinator: ()) {
        for subview in container.subviews { subview.removeFromSuperview() }
    }
}
