import SeekXUI
import SwiftUI

private let buttonGap: CGFloat = 10

/// 关注和私信这一排的颜色：没关注时的"关注"、关注了以后的"已关注"、"私信"
struct ProfileActionLooks {
    let follow: ButtonLook
    let followed: ButtonLook
    let message: ButtonLook

    /// 主页头部深色底上的：关注是浅蓝实心，已关注是更淡的白底、次要文字色，私信是半透明白底白字；还不能点时是半透明白底、次要文字色
    static let onHeader = ProfileActionLooks(
        follow: ButtonLook(container: Theme.solidOnDark, content: Theme.onSolidOnDark, disabledContainer: Theme.tileOnDark, disabledContent: Theme.contentOnDarkVariant),
        followed: ButtonLook(container: Theme.doneTileOnDark, content: Theme.contentOnDarkVariant, disabledContainer: Theme.tileOnDark, disabledContent: Theme.contentOnDarkVariant),
        message: ButtonLook(container: Theme.tileOnDark, content: Theme.contentOnDark, disabledContainer: Theme.tileOnDark, disabledContent: Theme.contentOnDarkVariant)
    )

    /// 用户卡片上的：关注是主色实心，已关注是灰底淡字，私信是灰底主色字
    static let onCard = ProfileActionLooks(
        follow: .solid,
        followed: ButtonLook(container: Theme.buttonFill, content: Theme.fadedText),
        message: .soft
    )
}

/// 主页头部和用户卡片上的关注、私信，一样宽：没关注时"关注"是实心的，关注了以后"已关注"变灰；
/// followEnabled 为 false 时关注不能点，following 是在等站点回应
struct FollowAndMessage: View {
    let followed: Bool
    let followEnabled: Bool
    let following: Bool
    let looks: ProfileActionLooks
    var messageEnabled = true
    let onFollow: () -> Void
    let onMessage: () -> Void

    var body: some View {
        HStack(spacing: buttonGap) {
            CapsuleButton(
                followed ? "已关注" : "关注",
                look: followed ? looks.followed : looks.follow,
                icon: Image(icon: followed ? .check : .add),
                busy: following,
                fills: true,
                action: onFollow
            )
            .disabled(!followEnabled)
            CapsuleButton("私信", look: looks.message, icon: Image(icon: .email), fills: true, action: onMessage)
                .disabled(!messageEnabled)
        }
    }
}

/// 长按名字时的两项，照 QQ 资料页：复制 uid、复制用户名；还不知道名字时只有复制 uid
func copyActions(uid: Int, name: String?, onCopy: @escaping (String) -> Void) -> [TextMenuAction] {
    var actions = [TextMenuAction("复制 uid") { onCopy(String(uid)) }]
    if let name {
        actions.append(TextMenuAction("复制用户名") { onCopy(name) })
    }
    return actions
}
