import SeekXData
import SeekXUI
import SwiftUI
import WebKit

private let widgetWidth: CGFloat = 320
private let widgetHeight: CGFloat = 90
private let cardPadding: CGFloat = 16
private let cardRadius: CGFloat = 24

/// app 最外层：正在跑的验证页都挂在界面里、压在页面最底下看不见，网页照常运行；等了一会儿还没通过的那一页盖在当前页面上让用户点。
/// 放在页面内容的下面一层
public struct VerificationHost: View {
    @ObservedObject private var verification: HumanVerification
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
        .onAppear(perform: showNext)
        .onChange(of: next?.id) { _ in showNext() }
        .modal(item: closing) { shown in
            VerificationCard(page: shown.page, asked: verification.asking.contains { $0 === shown.page })
        }
    }

    /// 该换到卡片上的那一页：卡片空着时，是等用户点的里面排在最前的
    private var next: ShownPage? {
        shown == nil ? verification.asking.first.map { ShownPage(page: $0) } : nil
    }

    private func showNext() {
        if let next { shown = next }
    }

    /// 卡片收起：还在等用户点就收起的（点了取消、点了外面）算用户取消
    private var closing: Binding<ShownPage?> {
        Binding {
            shown
        } set: { item in
            if item == nil, let page = shown?.page { verification.cancel(page) }
            shown = item
        }
    }
}

/// 盖在页面上的那一页
private struct ShownPage: Identifiable {
    let page: any VerificationPage
    var id: ObjectIdentifier { ObjectIdentifier(page) }
}

/// 盖在页面上的验证卡片：asked 变成 false（通过了）时收起；点取消、点外面都是取消。
/// Cloudflare 的整页验证撑到屏幕能用的高度，网页放不下时在里面上下滑；只有验证框时按内容的高度
private struct VerificationCard: View {
    let page: any VerificationPage
    let asked: Bool
    @ObservedObject private var state: VerificationState
    @EnvironmentObject private var modal: ModalPresentation

    init(page: any VerificationPage, asked: Bool) {
        self.page = page
        self.asked = asked
        state = page.state
    }

    var body: some View {
        let fullPage = state.status == .fullPage
        FloatingDialog {
            VStack(spacing: 0) {
                if fullPage {
                    heading
                    PageView(page: page).frame(maxWidth: widgetWidth, maxHeight: .infinity).padding(.top, 12)
                } else {
                    FitScroll {
                        VStack(spacing: 0) {
                            heading
                            PageView(page: page).frame(maxWidth: widgetWidth).frame(height: widgetHeight).padding(.top, 12)
                        }
                    }
                }
                PlainTextButton("取消") { modal.dismiss() }
            }
            .padding(cardPadding)
            .frame(maxWidth: widgetWidth + cardPadding * 2, maxHeight: fullPage ? .infinity : nil)
            .background(Theme.groupedCard, in: RoundedRectangle(cornerRadius: cardRadius))
            .padding(cardPadding)
        }
        .onChange(of: asked) { asking in
            if !asking { modal.dismiss() }
        }
    }

    /// 卡片上面的标题和说明
    private var heading: some View {
        VStack(spacing: 0) {
            Text("人机验证").textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
            Text("如果出现勾选框，请点击完成").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant).padding(.top, 4)
        }
    }
}

/// 验证页的网页；还没出验证框时转圈
private struct PageView: View {
    let page: any VerificationPage
    @ObservedObject private var state: VerificationState

    init(page: any VerificationPage) {
        self.page = page
        state = page.state
    }

    var body: some View {
        let pageShown = state.status == .widget || state.status == .fullPage
        ZStack {
            WebPage(view: page.view).opacity(pageShown ? 1 : 0)
            if !pageShown { Spinner() }
        }
    }
}

