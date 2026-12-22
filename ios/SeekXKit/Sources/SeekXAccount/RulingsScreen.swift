import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 网页管理记录表的表头，一条记录一张卡，左边一列写它们
private let rulingLabels = ["ID", "关联对象", "动作", "管理员", "时间"]

private let fieldPadding: CGFloat = 16
private let labelGap: CGFloat = 12

/// 第一页还没到时画几张占位卡
private let boneCards = 3

/// 管理记录：照网页的管理记录表，每条一张卡，左边是表头：ID、关联对象、动作、管理员、时间。名字点了打开这个人，"帖子""评论"点了进那一层
public struct RulingsScreen: View {
    private let onBack: () -> Void
    private let onOpenUser: OpenUser
    private let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void
    @StateObject private var list: PagedList<Ruling, Int>
    @State private var scrolled = false
    @State private var toasts = ToastState()

    public init(
        forum: Forum,
        onBack: @escaping () -> Void,
        onOpenUser: @escaping OpenUser,
        onOpenPost: @escaping (_ postId: Int, _ floor: Int?) -> Void
    ) {
        self.onBack = onBack
        self.onOpenUser = onOpenUser
        self.onOpenPost = onOpenPost
        _list = StateObject(wrappedValue: PagedList(id: \.id, errorText: { $0.userMessage }) { [rulings = forum.rulings] page in
            let result = try await rulings.page(page)
            return (result.items, result.next)
        })
    }

    public var body: some View {
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("管理记录").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            }
            RefreshScroll(scrolled: $scrolled, refresh: { await list.refresh(toasts: toasts) }) { _ in
                LazyVStack(spacing: 0) {
                    let items = list.items
                    if list.waitingFirst {
                        Skeleton {
                            VStack(spacing: 0) {
                                ForEach(0..<boneCards, id: \.self) { _ in RulingBone() }
                            }
                        }
                        .loadsMoreWhenShown(list)
                    } else if items.isEmpty {
                        Group {
                            if let error = list.error {
                                ListNote(error, action: "重试", perform: list.loadMore)
                            } else {
                                ListNote("还没有记录")
                            }
                        }
                        .padding(.top, 32)
                    } else {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, ruling in
                            RulingCard(ruling: ruling, onOpenUser: onOpenUser, onOpenPost: onOpenPost)
                                .loadsMore(list, at: index, of: items.count)
                        }
                        PagingStatus(list).padding(.vertical, 12)
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(toasts) }
    }
}

/// 一条记录一张卡，照网页表格的一行：ID、谁的帖子或评论、动作一件一行、管理员、时间
private struct RulingCard: View {
    let ruling: Ruling
    let onOpenUser: OpenUser
    let onOpenPost: (_ postId: Int, _ floor: Int?) -> Void

    var body: some View {
        GroupCard {
            Field("ID") { Text(verbatim: "\(ruling.id)") }
            SettingDivider()
            Field("关联对象") {
                HStack(spacing: 0) {
                    UserLink(user: ruling.target, open: onOpenUser)
                    if let floor = ruling.floor {
                        Text(" 的 ").layoutPriority(1)
                        Button(floor.floor == 0 ? "帖子" : "评论") { onOpenPost(floor.postId, floor.floor) }
                            .foregroundStyle(Theme.primary)
                            .buttonStyle(.plainFade)
                            .layoutPriority(1)
                    }
                }
            }
            SettingDivider()
            Field("动作") { Text(ruling.actions.joined(separator: "\n")) }
            SettingDivider()
            Field("管理员") { UserLink(user: ruling.admin, open: onOpenUser) }
            if let time = ruling.time {
                SettingDivider()
                Field("时间") { Text(NodeSeek.rulingTimeText(time, zone: .current)) }
            }
        }
        .padding(.top, groupCardGap)
    }
}

/// 卡里的一行：左边灰色的表头，右边内容；表头那一列按最长的表头留宽，字号变大时跟着变宽。
/// 辅助功能的大字号时表头那一列太宽、内容挤得放不下，改成表头在上、内容在下
private struct Field<Content: View>: View {
    let label: String
    let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).foregroundStyle(Theme.onSurfaceVariant)
                    content.foregroundStyle(Theme.onSurface)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: labelGap) {
                    LabelColumn {
                        Text(label).foregroundStyle(Theme.onSurfaceVariant)
                    }
                    content
                        .foregroundStyle(Theme.onSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .textStyle(.bodyMedium)
        .padding(.horizontal, fieldPadding)
        .padding(.vertical, 10)
    }
}

/// 表头那一列：和最长的表头一样宽，里面放 content
private struct LabelColumn<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(rulingLabels, id: \.self) { Text($0).hidden() }
            content
        }
        .accessibilityElement(children: .combine)
    }
}

/// 一个人的名字，主题色，点了打开这个人
private struct UserLink: View {
    let user: SiteUser
    let open: OpenUser

    var body: some View {
        UserButton(uid: user.uid, name: user.name, shape: .text, open: open) {
            Text(nameOrUid(user.name, user.uid)).foregroundStyle(Theme.primary).lineLimit(1)
        }
    }
}

/// 一张记录卡的占位：五行，表头和内容
private struct RulingBone: View {
    var body: some View {
        GroupCard {
            ForEach(Array(rulingLabels.indices), id: \.self) { index in
                if index > 0 { SettingDivider() }
                HStack(spacing: labelGap) {
                    LabelColumn { EmptyView() }
                        .overlay { TextBone(.bodyMedium) }
                    TextBone(.bodyMedium).widthFraction(index == 2 ? 0.8 : 0.4)
                }
                .textStyle(.bodyMedium)
                .padding(.horizontal, fieldPadding)
                .padding(.vertical, 10)
            }
        }
        .padding(.top, groupCardGap)
    }
}
