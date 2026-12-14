import Combine
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI
import SwiftUI

private let avatarSize: CGFloat = 88
private let badgeSize: CGFloat = 28
private let badgeIcon: CGFloat = 14
/// 相机角标外面一圈底色，把角标和头像隔开
private let badgeRing: CGFloat = 2
private let previewAvatar: CGFloat = 28
private let previewCorner: CGFloat = 14

/// 编辑资料页：改三项文字和换头像各是一件事，这里只把它们放在一起
final class EditProfileModel: ObservableObject {
    let toasts: ToastState
    let introduction: IntroductionEditor
    let avatar: AvatarChange
    /// Readme 用的整页编辑器的工具：表情、图片上传
    let tools: EditorTools

    /// 页面读三项文字的编辑状态（取没取到、在改哪一项、在不在存），变了跟着通知
    private var introductionChanges: AnyCancellable?

    init(forum: Forum) {
        let toasts = ToastState()
        self.toasts = toasts
        introduction = IntroductionEditor(myProfile: forum.myProfile) { toasts.show($0) }
        avatar = AvatarChange(myProfile: forum.myProfile) { toasts.show($0) }
        tools = EditorTools(forum: forum)
        introductionChanges = introduction.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }
}

/// 编辑资料页：上面是大头像，下面 Bio、签名、Readme 各一行，点一行升起这一项的编辑层；Readme 用整页编辑器
public struct EditProfileScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    private let onBack: () -> Void
    @StateObject private var model: EditProfileModel
    @State private var picking = false

    public init(forum: Forum, onBack: @escaping () -> Void) {
        self.forum = forum
        sessionStore = forum.sessionStore
        self.onBack = onBack
        _model = StateObject(wrappedValue: EditProfileModel(forum: forum))
    }

    public var body: some View {
        let introduction = model.introduction
        let user = sessionStore.session.user
        VStack(spacing: 0) {
            TopBar(color: Theme.groupedBackground) {
                Text("编辑资料").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            ScrollView {
                VStack(spacing: 0) {
                    AvatarPicker(uid: user?.uid, change: model.avatar) { picking = true }
                    IntroductionCard(introduction: introduction.loaded, failure: introduction.failure, onOpen: introduction.open, onRetry: introduction.load)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 24)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(model.toasts) }
        .avatarChange(model.avatar, picking: $picking)
        .risingPage(item: fieldEditing) { field in
            FieldLayer(field: field, editor: introduction, uid: user?.uid, name: nameOrUid(user?.name, user?.uid))
        }
        .risingPage(item: readmeEditing) { _ in
            EditorPage(
                session: introduction.readmeSession,
                title: nil,
                tools: model.tools,
                submitting: introduction.submitting,
                sent: introduction.saved,
                onSubmit: introduction.save,
                toasts: introduction.toasts,
                startFocus: .content
            ) {
                EmptyView()
            }
        }
        .task { if introduction.loaded == nil { introduction.load() } }
    }

    /// 正在改的 Bio 或签名；编辑层收起时不再改
    private var fieldEditing: Binding<IntroductionField?> {
        let introduction = model.introduction
        return Binding { introduction.editing == .readme ? nil : introduction.editing } set: { if $0 == nil { introduction.close() } }
    }

    /// 正在改 Readme
    private var readmeEditing: Binding<IntroductionField?> {
        let introduction = model.introduction
        return Binding { introduction.editing == .readme ? .readme : nil } set: { if $0 == nil { introduction.close() } }
    }
}

/// 头像和右下角的相机角标，点了选图；刚换好时显示裁好的那张（newAvatar）
private struct AvatarPicker: View {
    let uid: Int?
    @ObservedObject var change: AvatarChange
    let onPick: () -> Void

    private var newAvatar: UIImage? { change.newAvatar }
    private var busy: Bool { change.reading }

    var body: some View {
        VStack(spacing: 8) {
            Button(action: onPick) {
                ZStack(alignment: .bottomTrailing) {
                    if let newAvatar {
                        Image(uiImage: newAvatar).resizable().scaledToFill().frame(width: avatarSize, height: avatarSize).clipShape(Circle())
                    } else {
                        Avatar(uid: uid, size: avatarSize)
                    }
                    ZStack {
                        Circle().fill(Theme.primary)
                        if busy {
                            ArcSpinner(size: badgeIcon, color: Theme.onPrimary.color)
                        } else {
                            Image(decorative: "camera", bundle: .module).sized(badgeIcon).foregroundStyle(Theme.onPrimary)
                        }
                    }
                    .frame(width: badgeSize - badgeRing * 2, height: badgeSize - badgeRing * 2)
                    .padding(badgeRing)
                    .background(Theme.groupedBackground, in: Circle())
                }
                .contentShape(Circle())
            }
            .buttonStyle(.fade)
            .disabled(busy)
            .accessibilityLabel("更换头像")
            Text("点头像更换").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
        }
        .padding(.top, 16)
        .padding(.bottom, 24)
    }
}

/// 三项各一行；还没取到时是"正在加载…"，取不到时写原因、点了重试
private struct IntroductionCard: View {
    let introduction: Introduction?
    let failure: String?
    let onOpen: (IntroductionField) -> Void
    let onRetry: () -> Void

    var body: some View {
        GroupCard {
            if let introduction {
                ForEach(Array(IntroductionField.allCases.enumerated()), id: \.element) { index, field in
                    if index > 0 { SettingDivider() }
                    let value = oneLine(field.read(introduction))
                    ValueRow(field.title, value: value.isEmpty ? "未填写" : value, action: { onOpen(field) })
                }
            } else {
                SettingStatus(failure: failure, retry: onRetry)
            }
        }
    }
}

/// 一行里显示的样子：换行和连着的空白并成一个空格
private func oneLine(_ text: String) -> String {
    text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

/// Bio、签名的编辑层，放在 `risingPage` 里：顶栏左边关掉、右边保存，下面是输入框（没打字时框里是网页的提示字）；
/// 签名的输入框里下面是格式工具，框下面多一块"预览"。存好后自己收起
private struct FieldLayer: View {
    let field: IntroductionField
    @ObservedObject var editor: IntroductionEditor
    let uid: Int?
    let name: String
    @ObservedObject private var text: EditorBuffer
    @State private var focused = false
    @FocusState private var bioFocused: Bool
    @EnvironmentObject private var modal: ModalPresentation

    init(field: IntroductionField, editor: IntroductionEditor, uid: Int?, name: String) {
        self.field = field
        self.editor = editor
        self.uid = uid
        self.name = name
        text = editor.text
    }

    var body: some View {
        ZStack {
            if modal.isShown {
                page.transition(.move(edge: .bottom))
            }
        }
        .onChange(of: editor.saved) { now in
            if now { modal.dismiss() }
        }
        .onPresented {
            if field == .bio { bioFocused = true } else { focused = true }
        }
    }

    private var page: some View {
        VStack(spacing: 0) {
            TopBar(centered: false, color: Theme.groupedBackground) {
                Text(field.title).textStyle(.titleLarge).padding(.leading, 4)
            } navigation: {
                PlainIconButton("关闭", action: { modal.dismiss() }) { Image(icon: .close) }
            } actions: {
                PlainTextButton("保存", busy: editor.submitting, action: editor.save)
            }
            ScrollView {
                VStack(spacing: 0) {
                    switch field {
                    case .bio:
                        FormField(text: Binding(get: { text.text }, set: { text.setText($0) }), placeholder: field.placeholder)
                            .focused($bioFocused)
                    default:
                        EditorTextArea(buffer: text, placeholder: field.placeholder, focused: $focused) {
                            InlineToolStrip(buffer: text, chatTo: uid)
                        }
                    }
                    if field == .signature {
                        SignaturePreview(uid: uid, name: name, signature: text.text)
                            .padding(.top, 24)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 16)
                .pageWidth()
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.groupedBackground, ignoresSafeAreaEdges: .all)
        .overlay { ToastHost(editor.toasts) }
    }
}

/// 签名的预览：一层楼的作者、一句正文，下面是签名，和楼层下面的签名一样画；链接点了不打开
private struct SignaturePreview: View {
    let uid: Int?
    let name: String
    let signature: String
    @State private var toasts = ToastState()
    @State private var imageSizes = ImageSizes()
    @State private var blockStates = BlockStates()

    var body: some View {
        let inlines = NodeSeek.signatureInlines(signature)
        VStack(alignment: .leading, spacing: 0) {
            Text("预览").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant).padding(.leading, 4).padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Avatar(uid: uid, size: previewAvatar)
                    Text(name).textStyle(.bodyMedium).fontWeight(.semibold)
                }
                Text("这是一层回复的正文。").textStyle(.bodyMedium).padding(.top, 8)
                if !inlines.isEmpty {
                    Signature(inlines, context: context)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.groupedCard, in: RoundedRectangle(cornerRadius: previewCorner))
        }
    }

    private var context: ContentContext {
        ContentContext(
            openFloor: { _ in },
            openPost: { _, _ in },
            openUser: nil,
            openOutside: { _ in },
            openImage: { _, _ in },
            toasts: toasts,
            uids: [:],
            imageSizes: imageSizes,
            blockStates: blockStates
        )
    }
}
