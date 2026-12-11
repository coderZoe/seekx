import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let boardAvatar: CGFloat = 34
private let boardRowPadding: CGFloat = 16
private let bannerRadius: CGFloat = 16
/// 名次格最窄的宽度
private let placeMinWidth: CGFloat = 30
/// 排行榜第一页还没到时画几行占位
private let boneRows = 8

/// 签到的两种，照网页排行榜页上两个按钮的先后：鸡腿 x 5、试试手气
private let checkInKinds: [CheckInKind] = [.fixed, .random]

/// 签到方式一行的三个选项：手动（nil），再是自动签到用的两种
private let checkInWays: [CheckInKind?] = [nil] + checkInKinds

private let manual = "手动"

/// 签到页的数据：排行榜一页页取，第一页和今天的进度一起取（`Attendance.refreshToday`），由排行榜的占位出现时去取；签到后重新取第一页
@Observable
final class CheckInModel {
    let toasts = ToastState()
    let list: PagedList<CheckInEntry, Int>

    /// 正在签到
    private(set) var busy = false

    @ObservationIgnored private let attendance: Attendance

    init(attendance: Attendance) {
        self.attendance = attendance
        list = PagedList(id: \.uid, errorText: { $0.userMessage }) { [attendance] page in
            let board = if let page { try await attendance.boardPage(page) } else { try await attendance.refreshToday() }
            return (board.items, board.next)
        }
    }

    /// 签到：签上了、站点不让签、没签成的原因都写成一条提示；站点回答了之后重新取第一页
    func checkIn(_ kind: CheckInKind) {
        guard !busy else { return }
        busy = true
        Task { [weak self, attendance, list] in
            do {
                switch try await attendance.checkIn(kind) {
                case .done(let message, _): self?.toasts.show(.done(message))
                case .refused(let reason): self?.toasts.show(.failed(reason))
                }
                list.reload()
            } catch {
                if !(error is CancellationError) { self?.toasts.show(.failed(error.userMessage)) }
            }
            self?.busy = false
        }
    }

    func setWay(_ kind: CheckInKind?) {
        attendance.setCheckInWay(kind)
    }
}

/// 签到页，照网页的排行榜页：上面签到，中间自动签到，下面今日签到鸡腿排行榜；focus 是设置搜索要闪一下的那一行
public struct CheckInScreen: View {
    private let forum: Forum
    @ObservedObject private var attendance: Attendance
    private let focus: String?
    private let onBack: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    @State private var model: CheckInModel
    @State private var scrolled = false

    public init(forum: Forum, focus: String?, onBack: @escaping () -> Void, onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void) {
        self.forum = forum
        attendance = forum.attendance
        self.focus = focus
        self.onBack = onBack
        self.onOpenProfile = onOpenProfile
        _model = State(initialValue: CheckInModel(attendance: forum.attendance))
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("签到").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: model.list.refresh) { proxy in
                LazyVStack(spacing: 0) {
                    Status(board: attendance.board, busy: model.busy, onCheckIn: model.checkIn)
                    if let auto = attendance.autoCheckIn {
                        GroupCard {
                            SettingRow("签到方式") {
                                // 写入不直接传 model.setWay：Xcode 26 的编译器给这个方法生成转换代码时会崩溃
                                Segmented(
                                    checkInWays,
                                    selected: Binding(get: { auto.enabled ? auto.kind : nil }, set: { model.setWay($0) }),
                                    label: { $0.map(NodeSeek.checkInKindText) ?? manual }
                                )
                            }
                        }
                        .padding(.top, 14)
                    }
                    GroupTitle(NodeSeek.checkInBoardTitle)
                    Ranks(list: model.list, onOpenProfile: onOpenProfile)
                }
                .padding(.top, 2)
                .padding(.bottom, 16)
                .settingFocus(focus.map { SettingFocusRequest(title: $0) }, proxy: proxy)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(model.toasts) }
    }
}

/// 最上面一条：还没取到时是占位；签过是蓝色淡底上网页的那句；没签是"今日还未签到"和两个按钮，正在签时按钮点不了
private struct Status: View {
    let board: CheckInBoard?
    let busy: Bool
    let onCheckIn: (CheckInKind) -> Void

    var body: some View {
        if let board {
            if let gain = board.myGain, let order = board.myOrder {
                Text(NodeSeek.checkInSignedText(gain: gain, order: order))
                    .textStyle(.titleSmall)
                    .foregroundStyle(Theme.onNoticeTile)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(Theme.noticeTile, in: RoundedRectangle(cornerRadius: bannerRadius))
                    .padding(.horizontal, groupCardMargin)
                    .pageWidth()
            } else {
                GroupCard {
                    VStack(spacing: 0) {
                        Text(NodeSeek.checkInUnsigned).textStyle(.titleSmall).foregroundStyle(Theme.onSurface)
                        HStack(spacing: 10) {
                            ForEach(checkInKinds, id: \.self) { kind in
                                CapsuleButton(NodeSeek.checkInKindText(kind), size: .large, look: .soft, fills: true) { onCheckIn(kind) }
                                    .disabled(busy)
                            }
                        }
                        .padding(.top, 12)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
                }
            }
        } else {
            Skeleton {
                GroupCard {
                    TextBone(.titleSmall)
                        .widthFraction(0.6)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .padding(.horizontal, 16)
                }
            }
        }
    }
}

/// 排行榜：第一页没到时是占位，出错时写原因能重试，有人时一张卡，最后是加载中、出错或到底了；名次格一样宽，放得下已经列出的最后一名
private struct Ranks: View {
    @ObservedObject var list: PagedList<CheckInEntry, Int>
    let onOpenProfile: (_ uid: Int, _ name: String?) -> Void

    var body: some View {
        let items = list.items
        if list.waitingFirst {
            Skeleton {
                GroupCard {
                    ForEach(0..<boneRows, id: \.self) { _ in RankBone() }
                }
            }
            .loadsMoreWhenShown(list)
        } else if items.isEmpty {
            Group {
                if let error = list.error {
                    ListNote(error, action: "重试", perform: list.loadMore)
                } else {
                    ListNote("今天还没有人签到")
                }
            }
            .padding(.top, 24)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.uid) { index, entry in
                    RankRow(place: index + 1, widest: items.count, entry: entry, first: index == 0, last: index == items.count - 1) {
                        onOpenProfile(entry.uid, entry.name)
                    }
                    .loadsMore(list, at: index, of: items.count)
                }
            }
            PagingStatus(list).padding(.vertical, 12)
        }
    }
}

/// 排行榜的一行：名次（前三名带颜色）、头像、名字、鸡腿数，一行行接成一张卡（`GroupRow`），点了进这个人的主页；
/// widest 是已经列出的最后一名，名次格按它的宽度排
private struct RankRow: View {
    let place: Int
    let widest: Int
    let entry: CheckInEntry
    let first: Bool
    let last: Bool
    let action: () -> Void

    var body: some View {
        GroupRow(first: first, last: last, dividerStart: boardRowPadding + placeMinWidth + 12 + boardAvatar + 12, action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Text(verbatim: "\(widest)").hidden()
                    Text(verbatim: "\(place)").foregroundStyle(Theme.boardPlace(place))
                }
                .textStyle(.titleSmall)
                .fontWeight(.bold)
                .frame(minWidth: placeMinWidth)
                Avatar(uid: entry.uid, size: boardAvatar)
                Text(nameOrUid(entry.name, entry.uid))
                    .textStyle(.bodyLarge)
                    .foregroundStyle(Theme.onSurface)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "\(entry.gain)").textStyle(.titleSmall).foregroundStyle(Theme.onSurfaceVariant)
            }
            .padding(.horizontal, boardRowPadding)
            .padding(.vertical, 9)
        }
    }
}

private struct RankBone: View {
    var body: some View {
        HStack(spacing: 12) {
            TextBone(.titleSmall).frame(width: placeMinWidth)
            AvatarBone(size: boardAvatar)
            TextBone(.bodyLarge).widthFraction(0.4)
        }
        .padding(.horizontal, boardRowPadding)
        .padding(.vertical, 9)
    }
}
