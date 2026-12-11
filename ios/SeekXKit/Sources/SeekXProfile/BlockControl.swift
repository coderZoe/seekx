import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 一个人屏蔽了没有：名单还没取到时不知道
enum Blocked {
    case unknown, no, yes
}

/// 页面上屏蔽和解除屏蔽的按钮：看着 `Blocks` 的名单；同一时间只改一个人，失败的原因交给 onError。
/// 是用户自己点的，页面关掉时已经发出的照样做完
@Observable
final class BlockButtons {
    /// 正在改的那个人，没在改时为 nil
    private(set) var target: Int?

    @ObservationIgnored private let blocks: Blocks
    @ObservationIgnored private let onError: (String) -> Void

    init(blocks: Blocks, onError: @escaping (String) -> Void) {
        self.blocks = blocks
        self.onError = onError
    }

    /// 正在改某个人
    var busy: Bool { target != nil }

    func stateOf(_ uid: Int?) -> Blocked {
        switch blocks.list.isBlocked(uid) {
        case true?: .yes
        case false?: .no
        case nil: .unknown
        }
    }

    /// 正在改 uid 这个人
    func changing(_ uid: Int?) -> Bool { uid != nil && target == uid }

    /// 知道屏蔽了没有时才能改；要屏蔽时还得知道名字，站点按名字屏蔽
    func canChange(_ uid: Int?, name: String?) -> Bool {
        switch stateOf(uid) {
        case .yes: true
        case .no: name != nil
        case .unknown: false
        }
    }

    func block(_ uid: Int, name: String) {
        change(uid) { [blocks] in try await blocks.block(uid, name: name) }
    }

    func unblock(_ uid: Int) {
        change(uid) { [blocks] in try await blocks.unblock(uid) }
    }

    private func change(_ uid: Int, _ action: @escaping () async throws -> Void) {
        guard !busy else { return }
        target = uid
        Task { [weak self] in
            do {
                try await action()
            } catch {
                if !(error is CancellationError) { self?.onError(error.userMessage) }
            }
            self?.target = nil
        }
    }
}

/// 主页上点了屏蔽或解除屏蔽之后从底部弹出的确认，放在 `.modal` 里：屏蔽用红字，解除屏蔽不算危险操作用主色
struct BlockConfirm: View {
    let buttons: BlockButtons
    @ObservedObject var blocks: Blocks
    let uid: Int
    let name: String?

    var body: some View {
        let blocked = blocks.list.isBlocked(uid) == true
        let shown = nameOrUid(name, uid)
        ActionPanel(
            title: blocked ? "解除屏蔽 \(shown)？" : "屏蔽 \(shown)？",
            message: blocked ? "这个人的帖子和评论会重新显示。" : "不再显示这个人的帖子和评论。",
            actions: [
                DialogAction(blocked ? "解除屏蔽" : "屏蔽", destructive: !blocked) {
                    if blocked {
                        buttons.unblock(uid)
                    } else if let name {
                        buttons.block(uid, name: name)
                    }
                },
            ]
        )
    }
}
