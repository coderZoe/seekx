import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 没有锚点时卡片离安全区上沿多远
nonisolated private let cardTop: CGFloat = 72
nonisolated private let cardMaxWidth: CGFloat = 420

/// 卡片离屏幕四边至少多远
nonisolated private let cardMargin: CGFloat = 20

/// 卡片和被点的那一块隔多远
nonisolated private let anchorGap: CGFloat = 8

/// 卡片出现时从多大长到原大小
nonisolated private let growFrom: CGFloat = 0.9

private let cardRadius: CGFloat = 24
private let cardAvatar: CGFloat = 60
private let identityRadius: CGFloat = 12

/// 还在取时几个灰块的长度：等级标签，加入天数那一行占一行的几成
private let levelBone: CGFloat = 32
private let joinedBone: CGFloat = 0.7

/// 卡片上的数据：这个人的信息和关注操作，已经有信息时再取失败、关注失败的原因写在卡片最下面
final class UserCardModel: ObservableObject {
    let toasts = ToastState()
    @Published private(set) var failure: String?
    private(set) var member: MemberState!
    private var opened = false

    /// 卡片读这个人的资料，资料变了跟着通知
    private var memberChanges: AnyCancellable?

    init(members: Members, uid: Int?, name: String?) {
        member = MemberState(members: members, uid: uid, name: name) { [weak self] in self?.failure = $0 }
        memberChanges = member.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }

    func open() {
        guard !opened else { return }
        opened = true
        member.load()
    }
}

/// 用户概览卡片，放在 `.modal` 里：头像、名字、等级和几项数字，下面是关注和私信；点头像和名字那一行进主页、长按弹出复制，点外面关闭。
/// uid 为 nil 时先按名字找人；没登录、看自己的卡片时没有按钮。挨着 anchor 放（遮罩在它那里留空，被点的东西照样亮着），没有 anchor 时停在顶部；放不下时里面上下滚动
public struct UserCard: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    private let anchor: CardAnchor?
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    private let onMessage: (_ uid: Int, _ name: String?) -> Void
    @StateObject private var model: UserCardModel
    @EnvironmentObject private var modal: ModalPresentation

    public init(
        forum: Forum,
        uid: Int?,
        name: String?,
        anchor: CardAnchor?,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        onMessage: @escaping (_ uid: Int, _ name: String?) -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        self.anchor = anchor
        self.onOpenProfile = onOpenProfile
        self.onMessage = onMessage
        _model = StateObject(wrappedValue: UserCardModel(members: forum.members, uid: uid, name: name))
    }

    public var body: some View {
        let state = model.member!
        let shownName = state.member?.name ?? state.name
        let session = sessionStore.session
        ZStack {
            if modal.isShown {
                // 遮罩铺满整个屏幕
                GeometryReader { proxy in
                    Scrim(hole: anchor?.outline.applying(Self.local(proxy)))
                }
                .ignoresSafeArea()
                .onTapGesture { modal.dismiss() }
                .transition(.opacity)
                .zIndex(0)
            }
            // 卡片只摆在安全区里：这一层的范围就是安全区
            GeometryReader { proxy in
                let local = anchor?.bounds.applying(Self.local(proxy))
                CardPlacement(anchor: local) {
                    CardContent(
                        state: state,
                        failure: model.failure,
                        actionsShown: session.user != nil && !session.isMe(state.uid),
                        onOpenProfile: { if let uid = state.uid { onOpenProfile(uid, shownName) } },
                        onMessage: { if let uid = state.uid { onMessage(uid, shownName) } },
                        onCopy: { Clipboard.copy($0, toasts: model.toasts) }
                    )
                    .background(Theme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: cardRadius))
                }
                // 卡片出现时从被点的那一块那边长出来、渐显，收起时反过来
                .scaleEffect(modal.isShown ? 1 : growFrom, anchor: Self.origin(local, in: proxy.size))
                .opacity(modal.isShown ? 1 : 0)
            }
            .zIndex(1)
        }
        .overlay { ToastHost(model.toasts) }
        .accessibilityAction(.escape) { modal.dismiss() }
        .task { model.open() }
    }

    /// 窗口里的位置换成 proxy 这一层里的位置
    private static func local(_ proxy: GeometryProxy) -> CGAffineTransform {
        let origin = proxy.frame(in: .global).origin
        return CGAffineTransform(translationX: -origin.x, y: -origin.y)
    }

    /// 卡片从哪长出来，按在这一层（size 大）里的位置算：被点的那一块（anchor）的中间；没有被点的那一块时是卡片停的顶上中间
    private static func origin(_ anchor: CGRect?, in size: CGSize) -> UnitPoint {
        let point = anchor.map { CGPoint(x: $0.midX, y: $0.midY) } ?? CGPoint(x: size.width / 2, y: cardTop)
        return UnitPoint(x: point.x / max(size.width, 1), y: point.y / max(size.height, 1))
    }
}

/// 卡片后面的遮罩，hole（被点的那一块的轮廓）那里留空，被点的东西照原样亮着；整块都能点
private struct Scrim: View {
    let hole: Path?

    var body: some View {
        ScrimShape(hole: hole)
            .fill(Theme.cardScrim, style: FillStyle(eoFill: true))
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }
}

private struct ScrimShape: Shape {
    let hole: Path?

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if let hole { path.addPath(hole) }
        return path
    }
}

/// 摆卡片：有锚点时放在它上面，上面放不下就放下面，都放不下时放空间大的那边，左右以它为中心、不出屏幕；没有锚点时停在顶部。
/// 给它的范围是安全区，离四边至少 `cardMargin`；第一次在真有地方的范围里摆好以后不换边，取到信息卡片变高时也不跳到另一边。
/// anchor 从给它的范围的左上角算起
private struct CardPlacement: Layout {
    let anchor: CGRect?

    struct Side {
        var above: Bool?
    }

    func makeCache(subviews: Subviews) -> Side { Side() }

    func updateCache(_ cache: inout Side, subviews: Subviews) {}

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Side) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Side) {
        // 盖层刚出来时会先按 0×0 排一遍，这时没有地方可摆，不定上下
        guard let card = subviews.first, !bounds.isEmpty else { return }
        let left = bounds.minX + cardMargin
        let right = bounds.maxX - cardMargin
        let top = bounds.minY + cardMargin
        let bottom = bounds.maxY - cardMargin
        let width = max(min(right - left, cardMaxWidth), 0)
        guard let anchor = anchor?.offsetBy(dx: bounds.minX, dy: bounds.minY) else {
            let y = bounds.minY + cardTop
            let size = card.sizeThatFits(ProposedViewSize(width: width, height: max(bottom - y, 0)))
            card.place(at: CGPoint(x: left + (right - left - width) / 2, y: y), proposal: ProposedViewSize(width: width, height: size.height))
            return
        }
        let roomBelow = max(bottom - anchor.maxY - anchorGap, 0)
        let roomAbove = max(anchor.minY - anchorGap - top, 0)
        let room = switch cache.above {
        case nil: max(roomAbove, roomBelow)
        case true?: roomAbove
        case false?: roomBelow
        }
        let size = card.sizeThatFits(ProposedViewSize(width: width, height: room))
        let above = cache.above ?? (size.height <= roomAbove || roomAbove >= roomBelow)
        cache.above = above
        let x = min(max(anchor.midX - width / 2, left), max(left, right - width))
        let y = above ? anchor.minY - anchorGap - size.height : anchor.maxY + anchorGap
        card.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: width, height: size.height))
    }
}

/// 卡片里面：放得下时按内容的高度，放不下时上下滚动。actionsShown 为 false 时没有下面的关注和私信
private struct CardContent: View {
    @ObservedObject var state: MemberState
    let failure: String?
    let actionsShown: Bool
    let onOpenProfile: () -> Void
    let onMessage: () -> Void
    let onCopy: (String) -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }

    private var content: some View {
        let member = state.member
        let lookup = state.lookup
        return Skeleton(active: lookup == .waiting) {
            VStack(alignment: .leading, spacing: 0) {
                Identity(state: state, onOpenProfile: onOpenProfile, onCopy: onCopy)
                if let bio = member?.bio {
                    Text(bio)
                        .textStyle(.bodyMedium)
                        .foregroundStyle(Theme.onSurface)
                        .lineLimit(2)
                        .padding(.top, 14)
                }
                Group {
                    switch lookup {
                    case .found(let member):
                        VStack(alignment: .leading, spacing: 8) {
                            Counts(member: member)
                            Text(verbatim: [joinedText(member), "主题帖 \(member.posts)", "评论 \(member.comments)"].compactMap { $0 }.joined(separator: " · "))
                                .textStyle(.bodyMedium)
                                .foregroundStyle(Theme.onSurfaceVariant)
                        }
                    case .notFound:
                        Text("不存在该用户").textStyle(.bodyMedium).foregroundStyle(Theme.onSurfaceVariant)
                    case .failed(let reason):
                        HStack(spacing: 8) {
                            Text(reason).textStyle(.bodyMedium).foregroundStyle(Theme.destructive).frame(maxWidth: .infinity, alignment: .leading)
                            PlainTextButton("重试") { state.load() }
                        }
                    case .waiting:
                        VStack(alignment: .leading, spacing: 8) {
                            Counts(member: nil)
                            TextBone(.bodyMedium).widthFraction(joinedBone)
                        }
                    }
                }
                .padding(.top, 14)
                if lookup != .notFound {
                    if actionsShown {
                        FollowAndMessage(
                            followed: member?.followed == true,
                            followEnabled: member != nil,
                            following: state.following,
                            looks: .onCard,
                            messageEnabled: state.uid != nil,
                            onFollow: state.toggleFollow,
                            onMessage: onMessage
                        )
                        .padding(.top, 20)
                    }
                    if let failure {
                        Text(failure).textStyle(.bodySmall).foregroundStyle(Theme.destructive).padding(.top, 10)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 头像和名字那一行：点了进主页，长按弹出复制；还不知道 uid 时只显示
private struct Identity: View {
    @ObservedObject var state: MemberState
    let onOpenProfile: () -> Void
    let onCopy: (String) -> Void

    var body: some View {
        let member = state.member
        let uid = state.uid
        LongPressMenu(
            actions: uid.map { copyActions(uid: $0, name: member?.name ?? state.name, onCopy: onCopy) } ?? [],
            longPressLabel: "复制",
            cornerRadius: identityRadius,
            onTap: uid != nil ? onOpenProfile : nil
        ) {
            HStack(spacing: 14) {
                Avatar(uid: uid, size: cardAvatar)
                VStack(alignment: .leading, spacing: 4) {
                    Text(nameOrUid(member?.name ?? state.name, uid))
                        .textStyle(.headlineSmall)
                        .foregroundStyle(Theme.onSurface)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let uid {
                            Text(verbatim: "uid \(uid)").textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                        }
                        if let member {
                            LevelTag(level: member.level)
                        } else if state.lookup == .waiting {
                            TagBone(width: levelBone)
                        }
                        if let roles = member?.roles, !roles.isEmpty {
                            RoleTags(roles)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if uid != nil {
                    Image(icon: .arrowRight).foregroundStyle(Theme.outline)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// 关注、粉丝、鸡腿、星辰四个数字，放不下时整项换行；member 为 nil 时还在取，数字是灰块
private struct Counts: View {
    let member: Member?

    var body: some View {
        FlowLayout(spacing: 16, lineSpacing: 4) {
            Stat(value: member?.follows, label: "关注", waiting: member == nil)
            Stat(value: member?.fans, label: "粉丝", waiting: member == nil)
            Stat(value: member?.coin, label: "鸡腿", waiting: member == nil)
            Stat(value: member?.stardust, label: "星辰", waiting: member == nil)
        }
    }
}
