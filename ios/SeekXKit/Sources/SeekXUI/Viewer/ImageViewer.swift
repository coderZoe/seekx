import SwiftUI
import UIKit

private let barSpinner: CGFloat = 14
/// 顶栏下面那道渐淡的暗色多伸出去多少
private let barShadeTail: CGFloat = 16

/// 全屏看图，放在 `.modal` 里：黑底，左右滑换图，双指缩放、放大后拖着挪，双击放大或还原，单击或者往下拖关掉，长按存进相册。
/// 一组图时从第 start 张（从 0 数）开始，顶上写第几张、一共几张；停在最后一张时调 onReachEnd，loadingMore 为 true 时计数后面转圈
public struct ImageViewer: View {
    private let urls: [String]
    private let start: Int
    private let counted: Bool
    private let loadingMore: Bool
    private let onReachEnd: () -> Void
    @State private var shown: Int
    @State private var settled: Int
    /// 往下拖了多远（0 到 1），黑底和顶栏跟着变淡
    @State private var dragged: CGFloat = 0
    @State private var saving: SavingImage?
    @State private var presses = 0
    @State private var needsSettings = false
    @State private var toasts = ToastState()
    @Environment(ModalPresentation.self) private var modal
    @Environment(\.siteImageFile) private var file
    @Environment(\.openURL) private var openURL

    /// 看一组图
    public init(urls: [String], start: Int, loadingMore: Bool = false, onReachEnd: @escaping () -> Void = {}) {
        self.urls = urls
        self.start = start
        counted = true
        self.loadingMore = loadingMore
        self.onReachEnd = onReachEnd
        _shown = State(initialValue: start)
        _settled = State(initialValue: start)
    }

    /// 看一张图，顶上不写第几张
    public init(url: String) {
        urls = [url]
        start = 0
        counted = false
        loadingMore = false
        onReachEnd = {}
        _shown = State(initialValue: 0)
        _settled = State(initialValue: 0)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(Theme.viewerBackdrop)
                .opacity(1 - dragged)
                .ignoresSafeArea()
            ViewerPager(urls: urls, start: start, events: events)
                .ignoresSafeArea()
            if counted {
                ViewerBar(position: shown + 1, count: urls.count, loadingMore: loadingMore) { modal.dismiss() }
                    .opacity(1 - dragged)
            }
        }
        .overlay { ToastHost(toasts) }
        .opacity(modal.isShown ? 1 : 0)
        .statusBarHidden()
        .accessibilityAction(.escape) { modal.dismiss() }
        .sensoryFeedback(Haptic.longPress, trigger: presses)
        .onChange(of: ReachState(page: settled, count: urls.count, loading: loadingMore), initial: true) { _, now in
            if !now.loading, now.page == now.count - 1 { onReachEnd() }
        }
        .modal(item: $saving) { image in
            ActionPanel(actions: [DialogAction("保存图片") { save(image.url) }])
                .statusBarHidden()
        }
        .modal(isPresented: $needsSettings) {
            AlertDialog(
                title: "无法保存图片",
                message: "需要允许添加照片才能把图片存进相册，请到系统设置里打开。",
                actions: [DialogAction("取消"), DialogAction("去设置", action: openSettings)]
            )
            .statusBarHidden()
        }
    }

    private var events: ViewerEvents {
        ViewerEvents(
            shown: { shown = $0 },
            settled: { settled = $0 },
            tap: { modal.dismiss() },
            longPress: { page in
                guard urls.indices.contains(page) else { return }
                presses += 1
                saving = SavingImage(url: urls[page])
            },
            drag: { progress in
                if progress == 0 {
                    withAnimation(.spring(duration: 0.3)) { dragged = 0 }
                } else {
                    dragged = progress
                }
            },
            dismiss: { modal.dismiss() }
        )
    }

    private func save(_ url: String) {
        Task {
            let result = await saveToPhotos(await file(url))
            if let toast = result.toast {
                toasts.show(toast)
            } else {
                needsSettings = true
            }
        }
    }

    private func openSettings() {
        guard let settings = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(settings) { accepted in
            if !accepted { toasts.show(.failed("打不开系统设置")) }
        }
    }
}

/// 长按要存的那张图
private struct SavingImage: Identifiable {
    let id = UUID()
    let url: String
}

/// 停在第几张、一共几张、是不是还在往后取：停在最后一张又没在取时往后取
private struct ReachState: Equatable {
    let page: Int
    let count: Int
    let loading: Bool
}

/// 看一组图时顶上的一栏：左边关闭，第几张、一共几张，后面还在取图时转圈；后面一道渐淡的暗色，压在浅色的图上也看得清
private struct ViewerBar: View {
    let position: Int
    let count: Int
    let loadingMore: Bool
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            BackButton(label: "关闭", action: onClose)
            Text(verbatim: "\(position) / \(count)")
                .textStyle(.bodyLarge)
            if loadingMore {
                ArcSpinner(size: barSpinner).padding(.leading, 10)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.contentOnDark)
        .barTextSize()
        .padding(.leading, 4)
        .padding(.top, 4)
        .padding(.bottom, barShadeTail)
        .background {
            LinearGradient(colors: Theme.viewerBarShade, startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        }
    }
}
