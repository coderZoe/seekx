import SeekXCore
import SeekXUI
import SwiftUI

private let cardRadius: CGFloat = 12
/// 公开投票每一项下面最多列出几个投了的人
private let votersShown = 8
private let voterAvatar: CGFloat = 20

/// 帖子里的投票，和网页一样：没投过时可以选择并提交（提交前确认一次，见 `PostVotes.ask`），投过或已锁定后显示每项的比例和票数，
/// 公开投票还显示投了的人；canVote 为 false（没登录）时只列出选项和结果
struct VoteCard: View {
    let id: Int
    @ObservedObject var votes: PostVotes
    let canVote: Bool

    var body: some View {
        let state = votes.state(id)
        VStack(spacing: 10) {
            if let info = state.info {
                VoteContent(info: info, state: state, canVote: canVote) { votes.choose(id, option: $0) } onSubmit: {
                    votes.ask(id)
                }
            } else if let error = state.error {
                VStack(spacing: 4) {
                    MetaText(error)
                    PlainTextButton("重试") { votes.load(id) }
                }
                .frame(maxWidth: .infinity)
            } else {
                Spinner().frame(maxWidth: .infinity)
            }
            MetaText(footer(state.info))
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Theme.surfaceContainerLow, in: RoundedRectangle(cornerRadius: cardRadius))
        .task(id: id) { votes.load(id) }
    }

    /// 和网页底部那行一样：投票的链接，公开还是匿名、锁定了没有
    private func footer(_ info: VoteInfo?) -> String {
        let kind = switch info {
        case nil: ""
        case let info? where info.isPublic: "（公开投票\(info.locked ? "，已锁定" : "")）"
        case let info?: "（匿名投票\(info.locked ? "，已锁定" : "")）"
        }
        return NodeSeek.voteLink(id) + kind
    }
}

/// 取到的投票：标题、各个选项，能投时下面一个"提交投票"
private struct VoteContent: View {
    let info: VoteInfo
    let state: VoteState
    let canVote: Bool
    let onChoose: (Int) -> Void
    let onSubmit: () -> Void

    var body: some View {
        let showResult = info.voted || info.locked
        VStack(spacing: 10) {
            Text(info.title)
                .textStyle(.titleMedium)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            ForEach(info.options, id: \.id) { option in
                OptionRow(
                    option: option,
                    multiple: info.multiple,
                    selected: option.chosen || state.selection.contains(option.id),
                    choosable: canVote,
                    total: info.totalVotes,
                    showResult: showResult,
                    showVoters: info.isPublic
                ) { onChoose(option.id) }
                .disabled(!canVote || showResult || state.submitting)
            }
            if canVote, !showResult {
                CapsuleButton("提交投票", look: .solid, busy: state.submitting, action: onSubmit)
                    .disabled(state.selection.isEmpty)
            }
        }
    }
}

/// 一个选项，整行能点。choosable 为 false 时前面没有单选或多选框；投过或锁定后下面是比例条、比例和票数，公开投票再列出投了的人
private struct OptionRow: View {
    let option: VoteOption
    let multiple: Bool
    let selected: Bool
    let choosable: Bool
    let total: Int
    let showResult: Bool
    let showVoters: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                if choosable {
                    if multiple { TickBox(checked: selected) } else { TickCircle(selected: selected) }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(option.text)
                        .textStyle(.bodyMedium)
                        .foregroundStyle(Theme.onSurface)
                    if showResult, let count = option.count {
                        let share = total == 0 ? 0 : Double(count) / Double(total)
                        HStack(spacing: 8) {
                            ProgressBar(fraction: share)
                            MetaText("\(Int((share * 100).rounded()))%  \(count) 票")
                        }
                        if showVoters, !option.voters.isEmpty {
                            HStack(spacing: 4) {
                                ForEach(option.voters.prefix(votersShown), id: \.self) { Avatar(uid: $0, size: voterAvatar) }
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        // 点不了时字照常，只有勾选框自己变淡
        .buttonStyle(.highlight)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
