import SeekXCore
import SwiftUI

private let rowAvatar: CGFloat = 48
private let cardRadius: CGFloat = 12
private let listPadding: CGFloat = 16
private let cardGap: CGFloat = 12

/// 第一次加载时画的占位卡片数，屏幕外的不会画出来
private let boneCards = 10

/// 一列人，每人一张卡片，点一张进这个人的主页；放在外面给的滚动区里
public struct MemberList: View {
    private let members: [MemberSummary]
    private let onOpenProfile: (MemberSummary) -> Void

    public init(_ members: [MemberSummary], onOpenProfile: @escaping (MemberSummary) -> Void) {
        self.members = members
        self.onOpenProfile = onOpenProfile
    }

    public var body: some View {
        LazyVStack(spacing: cardGap) {
            ForEach(members, id: \.uid) { member in
                Button { onOpenProfile(member) } label: { MemberCard(member: member) }
                    .buttonStyle(.highlight)
                    .clipShape(RoundedRectangle(cornerRadius: cardRadius))
            }
        }
        .padding(listPadding)
    }
}

/// 找人的结果，铺满给它的地方：正在找时画占位卡片，出错时写原因、能重试，没找到时说没有，找到了一人一张卡片；members 为 nil 是还没找过，空着。
/// scrolled 是结果往上滚过了，顶栏靠它画分界线
public struct MemberResults: View {
    private let members: [MemberSummary]?
    private let loading: Bool
    private let error: String?
    @Binding private var scrolled: Bool
    private let onRetry: () -> Void
    private let onOpenProfile: (MemberSummary) -> Void

    public init(
        members: [MemberSummary]?,
        loading: Bool,
        error: String?,
        scrolled: Binding<Bool> = .constant(false),
        onRetry: @escaping () -> Void,
        onOpenProfile: @escaping (MemberSummary) -> Void
    ) {
        self.members = members
        self.loading = loading
        self.error = error
        _scrolled = scrolled
        self.onRetry = onRetry
        self.onOpenProfile = onOpenProfile
    }

    public var body: some View {
        if loading {
            MemberListBone()
        } else if let error {
            StatusView(icon: Image(icon: .warning), title: "搜索失败", detail: error, action: StatusAction("重试", action: onRetry))
        } else if let members {
            if members.isEmpty {
                StatusView(icon: Image(icon: .person), title: "没有找到用户")
            } else {
                RefreshScroll(scrolled: $scrolled, refresh: nil) { _ in MemberList(members, onOpenProfile: onOpenProfile) }
            }
        } else {
            Color.clear
        }
    }
}

/// 名单还在取时的占位：几张和真卡片一样排版的卡片，铺满给它的地方，多出来的部分裁掉
public struct MemberListBone: View {
    public init() {}

    public var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                Skeleton {
                    VStack(spacing: cardGap) {
                        ForEach(0..<boneCards, id: \.self) { _ in
                            CardLayout {
                                AvatarBone(size: rowAvatar)
                            } name: {
                                TextBone(.titleSmall).frame(width: 88)
                            } meta: {
                                TextBone(.bodySmall).frame(width: 150)
                            }
                        }
                    }
                    .padding(listPadding)
                }
            }
            .clipped()
    }
}

/// 一张卡片：头像、名字，下面是等级、主题帖和评论数
private struct MemberCard: View {
    let member: MemberSummary

    var body: some View {
        CardLayout {
            Avatar(uid: member.uid, size: rowAvatar)
        } name: {
            Text(nameOrUid(member.name, member.uid))
                .textStyle(.titleSmall)
                .foregroundStyle(Theme.onSurface)
                .lineLimit(1)
        } meta: {
            Text(verbatim: "Lv \(member.level) · 主题帖 \(member.posts) · 评论 \(member.comments)")
                .textStyle(.bodySmall)
                .foregroundStyle(Theme.onSurfaceVariant)
        }
    }
}

/// 卡片的排版：左边头像，旁边上下两行；圆角、比页面深一档的底。真卡片和占位卡片共用
private struct CardLayout<Picture: View, Name: View, Meta: View>: View {
    @ViewBuilder let avatar: Picture
    @ViewBuilder let name: Name
    @ViewBuilder let meta: Meta

    var body: some View {
        HStack(spacing: 16) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                name
                meta
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.surfaceContainerHighest, in: RoundedRectangle(cornerRadius: cardRadius))
        .contentShape(Rectangle())
    }
}
