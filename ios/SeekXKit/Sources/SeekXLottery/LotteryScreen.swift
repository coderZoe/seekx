import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let avatarSize: CGFloat = 36
private let rowMinHeight: CGFloat = 56
private let waitingIcon: CGFloat = 36
private let boneRows = 4
/// 名字、"(重复)"、"我"和楼号之间的空
private let nameGap: CGFloat = 6

/// 开奖页走到哪一步
enum LotteryState {
    case waiting
    case drawing
    case failed(String)
    case drawn(LotteryResult)
}

/// 第一次显示时看一次时间：没到开奖时间就停在等待，和网页一样不自己刷新；到了就算名单。从名单里打开的帖子回来时还是原来的名单
final class LotteryModel: ObservableObject {
    @Published private(set) var state = LotteryState.waiting
    let toasts = ToastState()

    private let lotteries: Lotteries
    let draw: LotteryDraw
    private var task: Task<Void, Never>?
    private var opened = false

    init(lotteries: Lotteries, draw: LotteryDraw) {
        self.lotteries = lotteries
        self.draw = draw
    }

    func open() {
        guard !opened else { return }
        opened = true
        load()
    }

    func load() {
        guard NodeSeek.lotteryRevealed(draw) else {
            state = .waiting
            return
        }
        state = .drawing
        task?.cancel()
        task = Task { [weak self, lotteries, draw] in
            do {
                let result = try await lotteries.draw(draw)
                self?.state = .drawn(result)
            } catch is CancellationError {
            } catch {
                self?.state = .failed(error.userMessage)
            }
        }
    }
}

/// 开奖页，照网页开奖页：上面是抽奖信息，没到时间写网页的"未到开奖时间"，到了时间在手机上算出中奖名单；点名单里的一行跳到那一层
public struct LotteryScreen: View {
    private let onBack: () -> Void
    private let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    @StateObject private var model: LotteryModel
    @State private var scrolled = false

    public init(forum: Forum, draw: LotteryDraw, onBack: @escaping () -> Void, onOpenPost: @escaping (_ postId: Int, _ floor: Int?) -> Void) {
        self.onBack = onBack
        self.onOpenPost = onOpenPost
        _model = StateObject(wrappedValue: LotteryModel(lotteries: forum.lotteries, draw: draw))
    }

    public var body: some View {
        let draw = model.draw
        let digits = String(draw.count).count
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("抽奖").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                LazyVStack(spacing: 0) {
                    GroupTitle("抽奖信息")
                    DrawInfo(draw: draw) { onOpenPost(draw.postId, nil) }
                    switch model.state {
                    case .waiting:
                        Waiting(draw: draw).padding(.top, 22)
                    case .drawing:
                        GroupTitle("中奖名单")
                        DrawingBones(digits: digits)
                    case .failed(let message):
                        GroupTitle("中奖名单")
                        Failed(message: message, onRetry: model.load)
                    case .drawn(let result):
                        GroupTitle("中奖名单")
                        Winners(result: result, digits: digits) { onOpenPost(draw.postId, $0) }
                        CapsuleButton("生成@消息", size: .large, fills: true) { copyAtMessage(result) }
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                            .pageWidth()
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(model.toasts) }
        .task { model.open() }
    }

    private func copyAtMessage(_ result: LotteryResult) {
        if let message = NodeSeek.lotteryAtMessage(postId: model.draw.postId, entries: result.entries) {
            Clipboard.copy(message, toasts: model.toasts)
        } else {
            model.toasts.show(.hint("有中奖的人不知道名字，生成不了@消息"))
        }
    }
}

/// 抽奖信息，照网页表单的几项，只能看；点主题帖ID打开那个帖子
private struct DrawInfo: View {
    let draw: LotteryDraw
    let onOpenPost: () -> Void

    var body: some View {
        GroupCard {
            ValueRow("主题帖ID", value: String(draw.postId), action: onOpenPost)
            SettingDivider()
            ValueRow("开奖时间", value: NodeSeek.lotteryTimeText(draw.revealTime))
            SettingDivider()
            ValueRow("奖品数目", value: String(draw.count))
            SettingDivider()
            ValueRow("起始楼层", value: String(draw.start))
            SettingDivider()
            ValueRow("楼层去重", value: draw.removeDuplicated ? "是" : "否")
        }
    }
}

/// 中奖名单：顶上一条写我中没中，下面一行一层，名次格都一样宽，放得下 digits 位数。奖品数目写在链接里，可以有几千名，
/// 所以一行一项，放在懒加载的列表里，滑到哪画到哪
private struct Winners: View {
    let result: LotteryResult
    let digits: Int
    let onOpenFloor: (Int) -> Void

    var body: some View {
        let entries = result.entries
        GroupRow(first: true, last: entries.count <= 1) {
            Outcome(outcome: result.outcome)
            if let first = entries.first { row(first) }
        }
        ForEach(Array(entries.enumerated().dropFirst()), id: \.offset) { index, entry in
            GroupRow(first: false, last: index == entries.count - 1) { row(entry) }
        }
    }

    private func row(_ entry: LotteryEntry) -> some View {
        WinnerRow(entry: entry, mine: entry.floor.memberId == result.me, digits: digits) { onOpenFloor(entry.floor.floor) }
    }
}

/// 名单顶上的一条：我中没中，中了是金色
private struct Outcome: View {
    let outcome: LotteryOutcome

    var body: some View {
        let won = outcome == .won
        Text(outcome.text)
            .textStyle(.titleSmall)
            .fontWeight(outcome == .loggedOut ? .regular : .semibold)
            .foregroundStyle(won ? Theme.onAwardTile : Theme.onSurfaceVariant)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(won ? Theme.awardTile : Theme.fill)
    }
}

/// 名单里的一行：名次（重复的没有）、头像、名字、楼号；重复的名字划掉，后面写"(重复)"
private struct WinnerRow: View {
    let entry: LotteryEntry
    let mine: Bool
    let digits: Int
    let onTap: () -> Void

    var body: some View {
        let counted = entry.number != nil
        Button(action: onTap) {
            HStack(spacing: 0) {
                RankCell(number: entry.number, digits: digits)
                Avatar(uid: entry.floor.memberId, size: avatarSize).padding(.horizontal, 12)
                HStack(spacing: nameGap) {
                    Text(nameOrUid(entry.floor.name, entry.floor.memberId))
                        .textStyle(.bodyLarge)
                        .fontWeight(mine && counted ? .semibold : .regular)
                        .foregroundStyle(counted ? Theme.onSurface : Theme.outline)
                        .strikethrough(!counted)
                        .lineLimit(1)
                    if !counted {
                        Text("(重复)").textStyle(.bodySmall).foregroundStyle(Theme.outline)
                    }
                    if mine, counted {
                        Tag("我", color: Theme.onPrimaryContainer, background: Theme.primaryContainer, size: .compact)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "\(entry.floor.floor)楼").textStyle(.bodyMedium).foregroundStyle(Theme.primary).padding(.leading, nameGap)
                Image(icon: .arrowRight).sized(20).foregroundStyle(Theme.primary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.highlight)
        .accessibilityHint("跳到这一层")
    }
}

/// 没到开奖时间，照网页写"未到开奖时间"，下面写几点开奖
private struct Waiting: View {
    let draw: LotteryDraw

    var body: some View {
        GroupCard {
            VStack(spacing: 0) {
                Image(icon: .dateRange).sized(waitingIcon).foregroundStyle(Theme.primary)
                Text(NodeSeek.lotteryWaiting).textStyle(.titleMedium).padding(.top, 8)
                Text("\(NodeSeek.lotteryTimeText(draw.revealTime)) 开奖").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant).padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)
            .padding(.horizontal, 16)
        }
    }
}

/// 名次格：放得下 digits 位数（至少两位）那么宽，名次靠右；number 为 nil（重复的）时空着
private struct RankCell: View {
    let number: Int?
    let digits: Int

    var body: some View {
        ZStack(alignment: .trailing) {
            Text(verbatim: String(repeating: "8", count: max(digits, 2))).hidden()
            Text(verbatim: number.map(String.init) ?? "")
        }
        .textStyle(.titleMedium)
        .fontWeight(.bold)
        .foregroundStyle(Theme.lotteryRank)
        .lineLimit(1)
        .fixedSize()
    }
}

/// 正在向站点要楼层、向 drand 要随机数、在手机上算，名单先用灰块占位，名次格和名单一样宽
private struct DrawingBones: View {
    let digits: Int

    var body: some View {
        Skeleton {
            GroupCard {
                ForEach(0..<boneRows, id: \.self) { index in
                    if index > 0 { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 16) }
                    HStack(spacing: 0) {
                        RankCell(number: nil, digits: digits).padding(.trailing, 12)
                        Bone(Circle()).frame(width: avatarSize, height: avatarSize)
                        TextBone(.bodyLarge).frame(width: 110).padding(.leading, 12)
                        Spacer(minLength: 0)
                        TextBone(.bodyMedium).frame(width: 40)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: rowMinHeight)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 算不出来：站点拒绝时是它的原话，网络问题是 app 统一的说法，下面"重试"
private struct Failed: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        GroupCard {
            VStack(spacing: 4) {
                Text(message).textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant).multilineTextAlignment(.center)
                PlainTextButton("重试", action: onRetry)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
        }
    }
}
