import SeekXCore
import SeekXUI
import SwiftUI

/// 站点图标垫的大小、圆角和图标本身的大小
private let iconTile: CGFloat = 84
private let iconTileRadius: CGFloat = 20
private let iconSize: CGFloat = 68

/// 关于 NodeSeek：站点图标、名字和一句介绍（取自站长写的"NodeSeek旨在为主机爱好者打造高品质社区"），
/// 下面站点的介绍、隐私协议和服务条款、商家申请规则三篇帖子在 app 里打开，再下面一张是站点页脚里的官方地址和"联系我们"
public struct AboutNodeSeekScreen: View {
    private let onBack: () -> Void
    private let onOpenPost: (Int) -> Void
    @State private var toasts = ToastState()
    @Environment(\.openURL) private var openURL

    public init(onBack: @escaping () -> Void, onOpenPost: @escaping (Int) -> Void) {
        self.onBack = onBack
        self.onOpenPost = onOpenPost
    }

    public var body: some View {
        IntroPage(title: "关于 NodeSeek", toasts: toasts, onBack: onBack) {
            IntroCard {
                SiteImage(url: SiteIntro.iconUrl)
                    .frame(width: iconSize, height: iconSize)
                    .frame(width: iconTile, height: iconTile)
                    .background(Theme.siteIconTile, in: RoundedRectangle(cornerRadius: iconTileRadius))
                IntroName(text: "NodeSeek")
                IntroCaption(text: "主机爱好者的高品质社区")
            } rows: {
                ValueRow("关于本站", value: nil, action: { onOpenPost(SiteIntro.aboutPost) })
                SettingDivider()
                ValueRow("隐私协议和服务条款", value: nil, action: { onOpenPost(SiteIntro.termsPost) })
                SettingDivider()
                ValueRow("商家申请规则", value: nil, action: { onOpenPost(SiteIntro.providerRulesPost) })
            }
            GroupCard {
                ValueRow("官方网站", value: SiteIntro.websiteName, action: { openURL.outside(SiteIntro.website, toasts: toasts) })
                SettingDivider()
                ValueRow("电报频道", value: "@\(SiteIntro.telegramChannel)", action: { openTelegram(SiteIntro.telegramChannel) })
                SettingDivider()
                ValueRow("电报群组", value: "@\(SiteIntro.telegramGroup)", action: { openTelegram(SiteIntro.telegramGroup) })
                SettingDivider()
                ValueRow("联系电报", value: "@\(SiteIntro.contactTelegram)", action: { openTelegram(SiteIntro.contactTelegram) })
                SettingDivider()
                ValueRow("联系邮箱", value: SiteIntro.contactEmail, action: { openURL.outside("mailto:\(SiteIntro.contactEmail)", toasts: toasts) })
            }
            .padding(.bottom, groupCardGap)
        }
    }

    /// 在电报 app 里打开 name 这个频道、群组或账号，没装电报时用浏览器打开 t.me 上的同一个地址
    private func openTelegram(_ name: String) {
        guard let app = URL(string: SiteIntro.telegramAppUrl(name)) else { return }
        openURL(app) { accepted in
            if !accepted { openURL.outside(SiteIntro.telegramUrl(name), toasts: toasts) }
        }
    }
}
