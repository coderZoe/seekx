import Observation
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

private let titleAvatar: CGFloat = 26

/// 和一个人的私信：先显示内存里的对话，每次显示时从站点取一次，之后跟着私信那边取到的新内容显示，对方发来的标为已读；
/// 发私信交给 `Chats`，发出去还没在对话里出现的另外显示
@Observable
final class ChatModel {
    let uid: Int
    let toasts: ToastState
    let imageSizes = ImageSizes()
    let blockStates = BlockStates()
    /// 输入框里还没发出去的字
    let draft = EditorBuffer()
    /// 输入框上方的格式工具和上传图片
    let editorTools: EditorTools
    private(set) var error: String?

    /// 用户关掉了风险提醒，这次对话里不再显示
    private(set) var riskDismissed = false

    @ObservationIgnored private let chats: Chats
    @ObservationIgnored private let choices: EditorChoices
    @ObservationIgnored private var loading = false

    init(forum: Forum, uid: Int) {
        self.uid = uid
        chats = forum.chats
        choices = forum.editorChoices
        editorTools = EditorTools(forum: forum)
        toasts = ToastState()
    }

    /// 内存里的对话，还没取到时为 nil
    var chat: Chat? { chats.chat(uid) }

    /// 我发出去、还没在对话里出现的私信
    var outgoing: [OutgoingMessage] { chats.outgoing(uid) }

    /// 对方等级低时要显示的提醒，关掉了或者不用提醒时为 nil
    var riskAlert: [String]? { riskDismissed ? nil : chat?.peer?.riskAlert }

    /// 页面显示了（打开、从后面的页面回来、app 回到前台）：从站点取一次，对方发来没看的都标成已读
    func shown() async {
        await load()
        markViewed()
    }

    /// 显示着的时候对话内容变了：对方发来没看的都标成已读
    func markViewed() {
        chats.markViewed(uid)
    }

    func retry() {
        Task { await load() }
    }

    /// 把输入框里的字发出去，输入框清空
    func send() {
        let text = draft.text
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            try chats.send(uid, text: text, markdown: choices.chatMarkdown)
            draft.setText("")
        } catch {
            toasts.show(.failed(error.userMessage))
        }
    }

    func resend(_ key: Int) {
        chats.resend(uid, key: key)
    }

    func discard(_ key: Int) {
        chats.discard(uid, key: key)
    }

    func dismissRisk() {
        riskDismissed = true
    }

    /// 从站点取一次，取到的内容由 `Chats` 存着；正在取时不再取。还没有内容时没取到写在页面上，有内容时弹提示
    private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            try await chats.load(uid)
            error = nil
        } catch is CancellationError {
            return
        } catch {
            if chat == nil { self.error = error.userMessage } else { toasts.show(.failed(error.userMessage)) }
        }
    }
}

/// 点了感叹号、正在选重发还是删除的那条
private struct FailedMessage: Identifiable {
    let id: Int
}

/// 和一个人的私信对话：最新的在最下面，隔了一段时间的消息上面写时间，菜单里开关 Markdown、进对方主页，对方等级低时最上面提醒交易风险；
/// 没登录时只有去登录
public struct ChatScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var chats: Chats
    @ObservedObject private var choices: EditorChoices
    private let name: String?
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    private let onOpenChat: (_ uid: Int) -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    private let onLogin: () -> Void
    private let onOpenLottery: (LotteryDraw) -> Void
    @State private var model: ChatModel
    @State private var list = ChatListState()
    @State private var viewing: ViewedImage?
    @State private var failed: FailedMessage?
    @State private var alertHeight: CGFloat = 0
    @State private var visible = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.openURL) private var openURL

    public init(
        forum: Forum,
        uid: Int,
        name: String?,
        onBack: @escaping () -> Void,
        onOpenPost: @escaping (_ postId: Int, _ floor: Int?) -> Void,
        onOpenChat: @escaping (_ uid: Int) -> Void,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        onLogin: @escaping () -> Void,
        onOpenLottery: @escaping (LotteryDraw) -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        chats = forum.chats
        choices = forum.editorChoices
        self.name = name
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        self.onOpenChat = onOpenChat
        self.onOpenProfile = onOpenProfile
        self.onLogin = onLogin
        self.onOpenLottery = onOpenLottery
        _model = State(initialValue: ChatModel(forum: forum, uid: uid))
    }

    public var body: some View {
        let session = sessionStore.session
        let uid = model.uid
        let peerName = name ?? model.chat?.peer?.user.name
        let watching = visible && scenePhase == .active && session.user != nil
        let markdown = choices.chatMarkdown
        let short = verticalSizeClass == .compact
        VStack(spacing: 0) {
            TopBar(centered: false, lined: list.scrolled) {
                HStack(spacing: 8) {
                    Button { onOpenProfile(uid, peerName) } label: {
                        HStack(spacing: 10) {
                            Avatar(uid: uid, size: titleAvatar)
                            Text(nameOrUid(peerName, uid)).textStyle(.titleMedium).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plainFade)
                    .accessibilityHint("查看主页")
                    if short, markdown, session.user != nil {
                        MarkdownToolStrip(buffer: model.draft, tools: model.editorTools)
                    }
                }
            } navigation: {
                BackButton(action: onBack)
            } actions: {
                ChatMenu(markdown: choices.chatMarkdown, onToggleMarkdown: forum.editorChoices.toggleChatMarkdown) {
                    onOpenProfile(uid, peerName)
                }
            }
            content(session: session, peerName: peerName)
                .frame(maxHeight: .infinity)
            if session.user != nil {
                ChatInput(draft: model.draft, tools: model.editorTools, markdown: markdown, short: short, onSend: model.send)
            }
        }
        .background(Theme.surface)
        .overlay { ToastHost(model.toasts) }
        .modal(item: $viewing) { ImageViewer(url: $0.url) }
        .modal(item: $failed) { [model] failed in
            ActionPanel(actions: [
                DialogAction("重发") { model.resend(failed.id) },
                DialogAction("删除", destructive: true) { model.discard(failed.id) },
            ])
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .task(id: watching) {
            if watching { await model.shown() }
        }
        .onChange(of: model.chat?.messages.last?.id) { _ in
            if watching { model.markViewed() }
        }
    }

    @ViewBuilder
    private func content(session: SessionState, peerName: String?) -> some View {
        if case .expired = session {
            StatusView(icon: Image(icon: .email), title: "登录已失效", detail: "重新登录后查看私信", action: StatusAction("重新登录", action: onLogin))
        } else if session.user == nil {
            StatusView(icon: Image(icon: .email), title: "登录后查看私信", action: StatusAction("登录 NodeSeek", action: onLogin))
        } else if let chat = model.chat {
            let risk = model.riskAlert
            ZStack(alignment: .top) {
                ChatList(
                    rows: chatRows(chat.messages, model.outgoing),
                    topInset: risk == nil ? 0 : alertHeight,
                    myUid: session.user?.uid,
                    peerName: peerName,
                    myName: session.user?.name,
                    context: contentContext,
                    state: list,
                    onOpenSender: { [onOpenProfile] sender in onOpenProfile(sender, sender == session.user?.uid ? session.user?.name : peerName) },
                    onFailed: { failed = FailedMessage(id: $0) }
                )
                if let risk {
                    ChatRiskAlert(lines: risk, onDismiss: model.dismissRisk)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { alertHeight = $0 }
                }
            }
        } else if let error = model.error {
            StatusView(icon: Image(icon: .warning), title: "加载失败", detail: error, action: StatusAction("重试", action: model.retry))
        } else {
            ChatBone()
        }
    }

    /// 消息里的链接：站内的帖子、私信和用户主页在 app 里打开，图片看大图，别的交给系统
    private var contentContext: ContentContext {
        var context = ContentContext(
            openFloor: { _ in },
            openPost: onOpenPost,
            openUser: nil,
            openOutside: { [openURL, toasts = model.toasts] in openURL.outside($0, toasts: toasts) },
            openImage: { [$viewing] url, _ in $viewing.wrappedValue = ViewedImage(url: url) },
            toasts: model.toasts,
            uids: [:],
            imageSizes: model.imageSizes,
            blockStates: model.blockStates
        )
        context.openChat = onOpenChat
        context.openProfile = { [onOpenProfile] in onOpenProfile($0, nil) }
        context.openLottery = onOpenLottery
        return context
    }
}

/// 右上角的菜单：查看对方的主页；开关 Markdown 格式，开着时打勾
private struct ChatMenu: View {
    let markdown: Bool
    let onToggleMarkdown: () -> Void
    let onOpenProfile: () -> Void
    @State private var open = false

    var body: some View {
        PlainIconButton("更多", action: { open = true }) { Image(icon: .moreHoriz) }
            .popupMenu(isPresented: $open) {
                PopupMenuItem("查看主页", icon: Image(icon: .person), action: onOpenProfile)
                PopupMenuItem("Markdown 格式", icon: Image(icon: .textFields), checked: markdown, action: onToggleMarkdown)
            }
    }
}
