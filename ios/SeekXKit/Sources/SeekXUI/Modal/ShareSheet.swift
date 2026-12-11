import LinkPresentation
import SwiftUI
import UIKit

/// 要分享的一个链接；title 写在系统分享面板顶上
public struct SharedLink: Sendable {
    public let url: URL
    public let title: String?

    public init(url: URL, title: String?) {
        self.url = url
        self.title = title
    }
}

extension View {
    /// link 不为 nil 时弹出系统的分享面板，分享完或者关掉面板后改回 nil；iPad 上面板从这一块旁边弹出。
    /// 系统面板放在一层看不见的 `.modal` 里，等这一层出现了才弹：前一层（比如点了"分享"的菜单）收完了才盖上这一层，不会和它撞上
    public func shareSheet(_ link: Binding<SharedLink?>) -> some View {
        modifier(ShareSheetAnchor(link: link))
    }
}

private struct ShareSheetAnchor: ViewModifier {
    @Binding var link: SharedLink?
    @State private var anchor = CGRect.zero

    func body(content: Content) -> some View {
        // 在这里读出位置交给盖层：盖层的内容是事先交给系统全屏盖层的，在里面才读，拿到的可能是量到之前的旧值
        let anchor = anchor
        return content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { self.anchor = $0 }
            .modal(item: $link) { link in ShareLayer(link: link, anchor: anchor) }
    }
}

/// 弹系统分享面板的那一层：本身什么也不画，面板收起后这一层跟着收起
private struct ShareLayer: View {
    let link: SharedLink
    let anchor: CGRect
    @EnvironmentObject private var modal: ModalPresentation

    var body: some View {
        SharePresenter(link: link, anchor: anchor) { modal.dismiss() }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

private struct SharePresenter: UIViewControllerRepresentable {
    let link: SharedLink
    let anchor: CGRect
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> ShareController {
        ShareController(link: link, anchor: anchor, onFinish: onFinish)
    }

    func updateUIViewController(_ controller: ShareController, context: Context) {}
}

/// 这一层出现以后由它弹出系统的分享面板：iPad 上从 anchor（窗口里的位置）旁边弹出；面板关掉（分享完、取消、点外面）时调 onFinish
private final class ShareController: UIViewController {
    private let link: SharedLink
    private let anchor: CGRect
    private let onFinish: () -> Void
    private var presented = false

    init(link: SharedLink, anchor: CGRect, onFinish: @escaping () -> Void) {
        self.link = link
        self.anchor = anchor
        self.onFinish = onFinish
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func loadView() {
        view = UIView()
        view.backgroundColor = .clear
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !presented else { return }
        presented = true
        let sheet = UIActivityViewController(activityItems: [LinkSource(link)], applicationActivities: nil)
        sheet.completionWithItemsHandler = { [onFinish] _, _, _, _ in onFinish() }
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = view.convert(anchor, from: nil)
        }
        present(sheet, animated: true)
    }
}

/// 交给分享面板的链接，带上标题等现成的信息：系统就不自己去站点取网页的标题和图标。
/// 分享面板可能在后台线程上来要，这几个方法不限定在主线程，只读不变的 link
private final class LinkSource: NSObject, UIActivityItemSource {
    private let link: SharedLink

    init(_ link: SharedLink) {
        self.link = link
    }

    nonisolated func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
        link.url
    }

    nonisolated func activityViewController(_ controller: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        link.url
    }

    nonisolated func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.originalURL = link.url
        metadata.url = link.url
        metadata.title = link.title
        return metadata
    }
}
