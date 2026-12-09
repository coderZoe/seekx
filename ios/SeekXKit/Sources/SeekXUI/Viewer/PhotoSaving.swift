import Photos
import SwiftUI
import UIKit

extension View {
    /// 看图时长按后问要不要存进相册：url 不为 nil 时从下面弹出"保存图片"，点了把这张图原来的文件存进相册，存好、存不了在 toasts 里提示；
    /// 没有"添加照片"的权限时问要不要去系统设置打开。copyable 时多一项"复制链接"，有 onDelete 时最后多一项"删除"，参数是这张图的地址。
    /// 看图时状态栏藏着，这几层也不显示它
    func photoSaving(_ url: Binding<String?>, toasts: ToastState, copyable: Bool = false, onDelete: ((String) -> Void)? = nil) -> some View {
        modifier(PhotoSavingPrompt(url: url, toasts: toasts, copyable: copyable, onDelete: onDelete))
    }
}

private struct PhotoSavingPrompt: ViewModifier {
    @Binding var url: String?
    let toasts: ToastState
    let copyable: Bool
    let onDelete: ((String) -> Void)?
    @State private var needsSettings = false
    @Environment(\.siteImageFile) private var file
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .modal(item: $url) { url in
                ActionPanel(actions: actions(url))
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

    private func actions(_ url: String) -> [DialogAction] {
        var actions = [DialogAction("保存图片") { save(url) }]
        if copyable {
            actions.append(DialogAction("复制链接") { [toasts] in Clipboard.copy(url, toasts: toasts) })
        }
        if let onDelete {
            actions.append(DialogAction("删除", destructive: true) { onDelete(url) })
        }
        return actions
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

/// 存图进相册的结果：存好了、图没下载下来、存进相册没成、没有"添加照片"的权限
enum PhotoSaveResult {
    case saved, notDownloaded, notWritten, notAllowed

    /// 给用户的提示；没有权限时另外弹框，不在这里
    var toast: Toast? {
        switch self {
        case .saved: .done("已保存到相册")
        case .notDownloaded: .failed("图片没有下载下来，没能保存")
        case .notWritten: .failed("没能存进相册")
        case .notAllowed: nil
        }
    }
}

/// 把图片原来的文件存进相册。要"添加照片"的权限，第一次存时系统会问；相册认不出的格式转成 PNG 再存
func saveToPhotos(_ file: Data?) async -> PhotoSaveResult {
    guard let file else { return .notDownloaded }
    let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
    guard status == .authorized || status == .limited else { return .notAllowed }
    if await addToPhotos(file) { return .saved }
    guard let png = UIImage(data: file)?.pngData(), await addToPhotos(png) else { return .notWritten }
    return .saved
}

/// 存一张图的文件进相册，相册不认时返回 false。相册在它自己的后台线程上执行改动，所以这段不限定在主线程
nonisolated private func addToPhotos(_ file: Data) async -> Bool {
    do {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: file, options: nil)
        }
        return true
    } catch {
        return false
    }
}
