import Combine
import PhotosUI
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 编辑时上传图片：选好的图片按顺序一张张传到 NodeImage，传完一张就把它的 Markdown 插到光标处；关掉面板后没传完的照样插进草稿
final class ImageUploads: ObservableObject {
    /// 还没传完的张数
    @Published private(set) var waiting = 0
    /// 上一张没传成的原因，再传或点"知道了"时清掉
    @Published private(set) var error: String?
    let authorization: ImageHostAuth

    private let host: ImageHost
    /// 正在传的那一批，后选的排在它后面
    private var queue: Task<Void, Never>?

    init(host: ImageHost) {
        self.host = host
        authorization = ImageHostAuth(host: host)
    }

    func upload(_ items: [PhotosPickerItem], into text: EditorBuffer) {
        guard !items.isEmpty else { return }
        error = nil
        waiting += items.count
        let previous = queue
        queue = Task { [weak self, host] in
            await previous?.value
            for item in items {
                do {
                    let markdown = try await host.upload { try await item.loadTransferable(type: Data.self) }
                    text.insert(NodeSeek.imageSnippet(markdown))
                } catch is CancellationError {
                } catch {
                    self?.error = error.userMessage
                }
                self?.waiting -= 1
            }
        }
    }

    func dismissError() {
        error = nil
    }
}

/// 当前账号授权 NodeImage 图床：授权过没有、正在授权、授权失败的原因。用户在原生对话框里确认，授权在后台完成
public final class ImageHostAuth: ObservableObject {
    @Published public private(set) var error: String?
    @Published private(set) var authorizing = false
    /// 在这里授权成功的次数，每成功一次加一；对话框看到它变了就收起
    @Published private(set) var successes = 0

    private let host: ImageHost

    public init(host: ImageHost) {
        self.host = host
    }

    /// 当前账号授权过没有，授权过就能直接上传和管理图片；授权成功、密钥用不了、换账号时跟着变
    public var authorized: Bool { host.authorized }

    /// 用户在对话框里确认授权后调
    public func authorize() {
        guard !authorizing else { return }
        error = nil
        authorizing = true
        Task { [weak self, host] in
            do {
                try await host.authorize()
                self?.successes += 1
            } catch is CancellationError {
            } catch {
                self?.error = error.userMessage
            }
            self?.authorizing = false
        }
    }
}

/// 上传或管理图片前的授权确认，放在 `.modal` 里：用户点授权后在后台完成，成功了就自己收起，收起以后做 onAuthorized；授权中不能关掉
public struct ImageAuthDialog: View {
    @ObservedObject private var auth: ImageHostAuth
    private let onAuthorized: () -> Void
    @EnvironmentObject private var modal: ModalPresentation

    public init(auth: ImageHostAuth, onAuthorized: @escaping () -> Void = {}) {
        self.auth = auth
        self.onAuthorized = onAuthorized
    }

    public var body: some View {
        AlertDialog(
            title: "授权 NodeImage 图床",
            message: "当前账号授权一次，之后上传和管理图片都不用再授权。",
            dismissible: !auth.authorizing,
            actions: [
                DialogAction("取消", enabled: !auth.authorizing),
                DialogAction(auth.error != nil ? "重试" : "授权", enabled: !auth.authorizing, closes: false) { auth.authorize() },
            ]
        ) {
            if auth.authorizing {
                ProgressNote("正在授权…")
            } else if let error = auth.error {
                Text(error)
                    .textStyle(.bodySmall)
                    .foregroundStyle(Theme.destructive)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .onChange(of: auth.successes) { _ in modal.dismiss(then: onAuthorized) }
    }
}

extension View {
    /// 发送按钮用：tools 里还有图片没传完时不能点
    public func disabledWhileUploading(_ tools: EditorTools) -> some View {
        modifier(DisabledWhileUploading(uploads: tools.uploads))
    }
}

/// 还有图片没传完时不能点
struct DisabledWhileUploading: ViewModifier {
    @ObservedObject var uploads: ImageUploads

    func body(content: Content) -> some View {
        content.disabled(uploads.waiting > 0)
    }
}

/// 正在上传图片或上传失败时的一行说明，没有时不占地方
public struct ImageUploadStatus: View {
    @ObservedObject var uploads: ImageUploads

    init(uploads: ImageUploads) {
        self.uploads = uploads
    }

    /// 窗口矮、工具在顶栏里时，页面在输入框上面放一行
    public init(tools: EditorTools) {
        uploads = tools.uploads
    }

    public var body: some View {
        if uploads.waiting > 0 {
            ProgressNote("正在上传 \(uploads.waiting) 张图片…")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.top, 6)
        } else if let error = uploads.error {
            HStack(spacing: 8) {
                Text(error).textStyle(.bodySmall).foregroundStyle(Theme.destructive).frame(maxWidth: .infinity, alignment: .leading)
                PlainTextButton("知道了", action: uploads.dismissError)
            }
            .padding(.leading, 12)
            .padding(.top, 6)
        }
    }
}
