import Foundation
import SeekXCore
import SeekXUI
import SwiftUI

private let avatarSize: CGFloat = 76
private let avatarRing: CGFloat = 2
private let bioRadius: CGFloat = 10

/// 还在取时几个灰块的长度：加入天数、等级标签，一句话介绍占一行的几成
private let joinedBone: CGFloat = 56
private let tagBone: CGFloat = 36
private let bioBone: CGFloat = 0.7

private let noBio = "这个人很懒，什么都没写"

/// 下面标签栏盖住头部底边的高度，圆角露出下面的颜色
let sheetOverlap: CGFloat = 16

/// 自己主页上四项数字点开的页：我的关注和粉丝（站点不给别人的名单）、鸡腿记录、星辰记录
struct OwnPages {
    let onOpenFollows: (FollowTab) -> Void
    let onOpenCoins: () -> Void
    let onOpenStardust: () -> Void
}

/// 主页顶部：大头像、名字、uid 和加入天数、等级和身份、一句话介绍、四项数字，登录后看别人的主页时再加关注和私信。
/// 点头像看大头像，长按名字那一块弹出复制，交给 onCopy；topSpace 给顶栏留位置，下面留出标签栏盖住的高度；own 是自己主页上四项数字点开的页
struct ProfileHeader: View {
    let uid: Int
    /// 打开主页时已经知道的名字，只知道 uid 时为 nil
    let name: String?
    let lookup: MemberLookup
    /// 在等站点回应关注或取消关注
    let following: Bool
    /// 有没有关注、私信这两个按钮：登录后看别人的主页才有
    let actionsShown: Bool
    /// 我屏蔽了这个人
    let blocked: Bool
    let topSpace: CGFloat
    let own: OwnPages?
    let onFollow: () -> Void
    let onMessage: () -> Void
    let onRetry: () -> Void
    let onCopy: (String) -> Void
    @State private var viewingAvatar = false

    var body: some View {
        let member = lookup.member
        let waiting = lookup == .waiting
        Skeleton(active: waiting) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    Button { viewingAvatar = true } label: {
                        Avatar(uid: uid, size: avatarSize)
                            .overlay { Circle().strokeBorder(Theme.contentOnDark, lineWidth: avatarRing) }
                    }
                    .buttonStyle(.fade)
                    .accessibilityLabel("看大头像")
                    VStack(alignment: .leading, spacing: 8) {
                        LongPressMenu(actions: copyActions(uid: uid, name: member?.name ?? name, onCopy: onCopy), longPressLabel: "复制") {
                            NameLines(uid: uid, name: member?.name ?? name, joined: member.flatMap(joinedText), waiting: waiting)
                        }
                        if let member {
                            HStack(spacing: 6) {
                                LevelTag(level: member.level, onDark: true)
                                if blocked {
                                    Tag("已屏蔽", color: Theme.destructive, background: Theme.destructiveTileOnDark)
                                }
                                if !member.roles.isEmpty {
                                    RoleTags(member.roles, onDark: true)
                                }
                            }
                        } else if waiting {
                            TagBone(width: tagBone)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Bio(bio: member?.bio, found: member != nil, waiting: waiting)
                    .padding(.top, 16)
                FlowLayout(spacing: 20, lineSpacing: 8) {
                    HeaderStat(value: member?.follows, label: "关注", waiting: waiting, action: own.map { own in { own.onOpenFollows(.following) } })
                    HeaderStat(value: member?.fans, label: "粉丝", waiting: waiting, action: own.map { own in { own.onOpenFollows(.followers) } })
                    HeaderStat(value: member?.coin, label: "鸡腿", waiting: waiting, action: own?.onOpenCoins)
                    HeaderStat(value: member?.stardust, label: "星辰", waiting: waiting, action: own?.onOpenStardust)
                }
                .padding(.top, 16)
                if case .failed(let reason) = lookup {
                    HStack(spacing: 8) {
                        Text(reason).textStyle(.bodySmall).frame(maxWidth: .infinity, alignment: .leading)
                        PlainTextButton("重试", color: Theme.contentOnDark, action: onRetry)
                    }
                    .padding(.top, 12)
                }
                if actionsShown {
                    FollowAndMessage(
                        followed: member?.followed == true,
                        followEnabled: member != nil,
                        following: following,
                        looks: .onHeader,
                        onFollow: onFollow,
                        onMessage: onMessage
                    )
                    .padding(.top, 18)
                }
            }
            .padding(.top, topSpace)
            .padding(.bottom, sheetOverlap + 20)
            .padding(.horizontal, 20)
            .foregroundStyle(Theme.contentOnDark)
        }
        .modal(isPresented: $viewingAvatar) { AvatarViewer(uid: uid) }
    }
}

/// 名字，下面一行灰字 uid 和加入天数；还在取时加入天数画成灰块
private struct NameLines: View {
    let uid: Int
    let name: String?
    let joined: String?
    let waiting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name ?? "uid \(uid)")
                .textStyle(.headlineSmall)
                .lineLimit(1)
            HStack(spacing: 4) {
                Text(verbatim: ["uid \(uid)", joined].compactMap { $0 }.joined(separator: " · "))
                if waiting {
                    Text(verbatim: "·")
                    TextBone(.bodySmall).frame(width: joinedBone)
                }
            }
            .textStyle(.bodySmall)
            .foregroundStyle(Theme.contentOnDarkVariant)
        }
    }
}

/// 一句话介绍，放在淡白的小块里，最多两行；没写时照写一句斜体灰字，还在取时是灰块
private struct Bio: View {
    let bio: String?
    let found: Bool
    let waiting: Bool

    var body: some View {
        Group {
            if waiting {
                TextBone(.bodyMedium).widthFraction(bioBone)
            } else if let bio {
                Text(bio).lineLimit(2)
            } else {
                // 没取到时留一行空着，小块的高度不变
                Text(verbatim: found ? noBio : " ").italic().foregroundStyle(Theme.contentOnDarkVariant)
            }
        }
        .textStyle(.bodyMedium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.tileOnDark, in: RoundedRectangle(cornerRadius: bioRadius))
    }
}

/// 头部深色底上的一项数字，action 不为 nil 时能点，见 `OwnPages`
private struct HeaderStat: View {
    let value: Int?
    let label: String
    let waiting: Bool
    let action: (() -> Void)?

    var body: some View {
        let stat = Stat(value: value, label: label, waiting: waiting, numberStyle: .number, color: Theme.contentOnDark, labelColor: Theme.contentOnDarkVariant)
        if let action {
            Button(action: action) { stat }.buttonStyle(.fade)
        } else {
            stat
        }
    }
}

/// 加入了多少天，加入那天算第 1 天；站点没给加入时间时为 nil
private func joinedText(_ member: Member) -> String? {
    guard let joined = member.joinedAt else { return nil }
    return "加入 \(Int(Date.now.timeIntervalSince(joined) / 86_400) + 1) 天"
}
