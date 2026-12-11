import Observation
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let rowPadding: CGFloat = 16

/// 行里的字和右边按钮之间的空
private let buttonGap: CGFloat = 12
private let rowHeight: CGFloat = 56
private let userAvatar: CGFloat = 32
private let userAvatarGap: CGFloat = 12
private let sectionGap: CGFloat = 16

/// 还没取到名单时画几行占位
private let boneRows = 3

/// 屏蔽页上面切换的两栏
private enum BlockTab: CaseIterable {
    case users, posts

    var label: String {
        switch self {
        case .users: "用户"
        case .posts: "帖子"
        }
    }
}

/// 屏蔽页的操作：重新取名单，解除屏蔽的人和帖子；已经有名单时再取失败、解除失败都提示一次
@Observable
final class BlocksModel {
    let toasts: ToastState
    let buttons: BlockButtons

    @ObservationIgnored private let blocks: Blocks
    @ObservationIgnored private let blockedPosts: BlockedPosts

    init(blocks: Blocks, blockedPosts: BlockedPosts) {
        let toasts = ToastState()
        self.toasts = toasts
        self.blocks = blocks
        self.blockedPosts = blockedPosts
        buttons = BlockButtons(blocks: blocks) { toasts.show(.failed($0)) }
    }

    /// 重新取名单；下拉刷新时等取完再返回
    func refresh() async {
        do {
            try await blocks.refresh()
        } catch {
            if !(error is CancellationError) { toasts.show(.failed(error.userMessage)) }
        }
    }

    /// 屏蔽的帖子存在这台手机上，解除马上生效
    func unblockPost(_ postId: Int) {
        blockedPosts.unblock(postId)
    }
}

/// 屏蔽页：登录后切换用户和帖子，没登录时只有帖子；用户是站点的屏蔽名单，进来时重新取，帖子是在首页、推荐阅读左滑屏蔽、存在本机的
public struct BlocksScreen: View {
    private let forum: Forum
    @ObservedObject private var sessionStore: SessionStore
    @ObservedObject private var blocks: Blocks
    @ObservedObject private var blockedPosts: BlockedPosts
    private let onBack: () -> Void
    private let onAdd: () -> Void
    private let onOpenProfile: (_ uid: Int, _ name: String?) -> Void
    private let onOpenPost: (_ postId: Int, _ title: String?) -> Void
    @State private var model: BlocksModel
    @State private var chosen = BlockTab.users
    @State private var scrolled = false

    public init(
        forum: Forum,
        onBack: @escaping () -> Void,
        onAdd: @escaping () -> Void,
        onOpenProfile: @escaping (_ uid: Int, _ name: String?) -> Void,
        onOpenPost: @escaping (_ postId: Int, _ title: String?) -> Void
    ) {
        self.forum = forum
        sessionStore = forum.sessionStore
        blocks = forum.blocks
        blockedPosts = forum.blockedPosts
        self.onBack = onBack
        self.onAdd = onAdd
        self.onOpenProfile = onOpenProfile
        self.onOpenPost = onOpenPost
        _model = State(initialValue: BlocksModel(blocks: forum.blocks, blockedPosts: forum.blockedPosts))
    }

    public var body: some View {
        let loggedIn = sessionStore.session.user != nil
        let tab = loggedIn ? chosen : .posts
        VStack(spacing: 0) {
            TopBar(lined: scrolled, color: Theme.groupedBackground) {
                Text("屏蔽").textStyle(.titleLarge)
            } navigation: {
                BackButton(action: onBack)
            } actions: {
                if tab == .users {
                    PlainIconButton("添加要屏蔽的用户", action: onAdd) { Image(icon: .add) }
                }
            }
            RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in
                LazyVStack(spacing: 0) {
                    if loggedIn {
                        Segmented(BlockTab.allCases, selected: $chosen, fills: true) { $0.label }
                            .padding(.horizontal, rowPadding)
                            .padding(.vertical, 4)
                            .pageWidth()
                    }
                    Spacer().frame(height: sectionGap)
                    switch tab {
                    case .users:
                        Users(list: blocks.list, buttons: model.buttons, onRetry: { Task { await model.refresh() } }, onOpenProfile: onOpenProfile)
                    case .posts:
                        Posts(posts: blockedPosts.posts.all, onOpenPost: onOpenPost, onUnblock: model.unblockPost)
                    }
                }
                .padding(.bottom, sectionGap)
            }
        }
        .background(Theme.groupedBackground)
        .overlay { ToastHost(model.toasts) }
        .task(id: loggedIn) {
            if loggedIn { await model.refresh() }
        }
    }
}

/// 用户一栏：名单没到时是占位，取不到时写原因和重试，没有时写一句，有时一人一行
private struct Users: View {
    let list: BlockList
    let buttons: BlockButtons
    let onRetry: () -> Void
    let onOpenProfile: (_ uid: Int, _ name: String?) -> Void

    var body: some View {
        switch list {
        case .failed(let reason):
            ListNote(reason, action: "重试", perform: onRetry)
        case .loading, .loggedOut:
            Skeleton {
                GroupCard {
                    ForEach(0..<boneRows, id: \.self) { _ in UserBone() }
                }
            }
        case .loaded(let users):
            let members = users.members
            if members.isEmpty {
                ListNote("还没有屏蔽的用户")
            } else {
                ForEach(Array(members.enumerated()), id: \.element.uid) { index, member in
                    GroupRow(first: index == 0, last: index == members.count - 1, dividerStart: rowPadding + userAvatar + userAvatarGap) {
                        if let uid = member.uid { onOpenProfile(uid, member.name) }
                    } content: {
                        UserRow(member: member, busy: buttons.changing(member.uid), enabled: !buttons.busy || buttons.changing(member.uid)) {
                            if let uid = member.uid { buttons.unblock(uid) }
                        }
                    }
                }
            }
        }
    }
}

/// 帖子一栏：没有时写一句，有时一个帖子一行
private struct Posts: View {
    let posts: [BlockedPost]
    let onOpenPost: (_ postId: Int, _ title: String?) -> Void
    let onUnblock: (Int) -> Void

    var body: some View {
        if posts.isEmpty {
            ListNote("还没有屏蔽的帖子")
        } else {
            ForEach(Array(posts.enumerated()), id: \.element.postId) { index, post in
                GroupRow(first: index == 0, last: index == posts.count - 1) {
                    onOpenPost(post.postId, post.title)
                } content: {
                    HStack(spacing: 0) {
                        PostBrief(
                            title: post.title,
                            authorUid: post.authorUid,
                            authorName: post.authorName,
                            category: post.category,
                            readLimit: nil,
                            time: post.lastActive.map { dayTitle(localDay($0)) }
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        UnblockButton(busy: false, enabled: true) { onUnblock(post.postId) }
                    }
                    .padding(.horizontal, rowPadding)
                    .padding(.vertical, 12)
                }
            }
        }
    }
}

/// 一个屏蔽的人：头像、名字，右边"解除"。正在解除他时按钮里转圈，正在解除别人时按钮不能点
private struct UserRow: View {
    let member: SiteUser
    let busy: Bool
    let enabled: Bool
    let onUnblock: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Avatar(uid: member.uid, size: userAvatar)
            Text(nameOrUid(member.name, member.uid))
                .textStyle(.bodyLarge)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, userAvatarGap)
            UnblockButton(busy: busy, enabled: enabled, action: onUnblock)
        }
        .frame(minHeight: rowHeight)
        .padding(.horizontal, rowPadding)
    }
}

/// 名单和帖子每行右边的"解除"：灰底小按钮，和前面的字隔开一点；等站点回应时字前面转圈，enabled 为 false 时（正在解除别人）不能点
private struct UnblockButton: View {
    let busy: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        CapsuleButton("解除", size: .small, busy: busy, action: action)
            .disabled(!enabled)
            .padding(.leading, buttonGap)
    }
}

/// 名单还没取到时的一行占位
private struct UserBone: View {
    var body: some View {
        HStack(spacing: userAvatarGap) {
            AvatarBone(size: userAvatar)
            TextBone(.bodyLarge).frame(width: 96)
        }
        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
        .padding(.horizontal, rowPadding)
    }
}
