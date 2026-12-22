import Combine
import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI

/// 编辑资料里能改的三项，和网页设置页"个人信息"的三个框一一对应：标题、网页框里的提示字（没打字时显示在框里，Readme 的在它的编辑器里）、
/// 从资料里读和改回资料里
enum IntroductionField: String, CaseIterable, Identifiable {
    case bio, signature, readme

    var id: Self { self }

    var title: String {
        switch self {
        case .bio: "Bio"
        case .signature: "签名"
        case .readme: "Readme"
        }
    }

    var placeholder: String? {
        switch self {
        case .bio: "请用一句话介绍自己"
        case .signature: "帖子内容下显示；支持markdown；不支持图片和引用"
        case .readme: nil
        }
    }

    func read(_ introduction: Introduction) -> String {
        switch self {
        case .bio: introduction.bio
        case .signature: introduction.signature
        case .readme: introduction.readme
        }
    }

    func write(_ introduction: Introduction, _ text: String) -> Introduction {
        var next = introduction
        switch self {
        case .bio: next.bio = text
        case .signature: next.signature = text
        case .readme: next.readme = text
        }
        return next
    }
}

/// 改 Bio、签名和 Readme：取到的三项、正在改的那一项和它的文字；保存时只换掉这一项，另两项用站点上现在的，存好后交给 onToast 网页的原话
final class IntroductionEditor: ObservableObject {
    /// 取到的三项，还没取到时为 nil
    @Published private(set) var loaded: Introduction?
    /// 取不到时给用户看的原因
    @Published private(set) var failure: String?
    /// 正在改的那一项，没在改时为 nil
    @Published private(set) var editing: IntroductionField?
    /// 这一次改的已经存好了，编辑层看到后自己收起
    @Published private(set) var saved = false
    @Published private(set) var submitting = false
    /// 正在改的那一项的文字
    let text = EditorBuffer()
    /// Readme 的整页编辑器编辑的就是 text
    let readmeSession: EditorSession
    /// 改某一项的那一层里的提示
    let toasts = ToastState()

    private let myProfile: MyProfile
    private let onToast: (Toast) -> Void
    private var loading: Task<Void, Never>?

    init(myProfile: MyProfile, onToast: @escaping (Toast) -> Void) {
        self.myProfile = myProfile
        self.onToast = onToast
        readmeSession = EditorSession(title: IntroductionField.readme.title, text: text, postId: nil, kind: .readme)
    }

    func load() {
        failure = nil
        loading?.cancel()
        loading = Task { [weak self, myProfile] in
            do {
                let introduction = try await myProfile.load()
                self?.loaded = introduction
            } catch is CancellationError {
            } catch {
                self?.failure = error.userMessage
            }
        }
    }

    func open(_ field: IntroductionField) {
        guard let current = loaded else { return }
        text.setText(field.read(current))
        saved = false
        editing = field
    }

    func close() {
        editing = nil
    }

    func save() {
        guard let field = editing, !submitting else { return }
        let typed = text.text
        submitting = true
        Task { [weak self, myProfile] in
            do {
                let next = try await myProfile.save { field.write($0, typed) }
                self?.loaded = next
                if self?.editing == field { self?.saved = true }
                self?.onToast(.done(NodeSeek.introductionSaved))
            } catch is CancellationError {
            } catch {
                self?.toasts.show(.failed(error.userMessage))
            }
            self?.submitting = false
        }
    }
}
