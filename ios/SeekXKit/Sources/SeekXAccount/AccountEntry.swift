import SeekXData
import SwiftUI

/// "我"页上的入口和设置搜索能打开的页；focus 是打开后要闪一下的那一行的标题，从设置搜索点进来时才有
public enum AccountEntry: Hashable, Sendable {
    /// 登录页：uid 是要重新登录的账号，添加账号时为 nil；note 是打开时要告诉用户的话
    case login(uid: Int?, note: String?)
    /// 自己的主页
    case profile(uid: Int, name: String?)
    case collections
    case history
    case blocks
    /// 屏蔽页右上角的搜人屏蔽
    case blockSearch
    case checkIn(focus: String?)
    case quickTools
    /// 快捷功能里的一项
    case tool(QuickTool)
    case generalSettings(focus: String?)
    /// 消息通知的设置，focus 是设置搜索点进来时要闪的那一行
    case notifications(focus: String?)
    case security
    case changePassword
    case twoFactor
    case email
    case telegram
    case signInHistory
    case about(focus: String?)
    case aboutNodeSeek
    case privacy
    case licenses
    /// 开源许可里一项的许可证原文，name 是开源许可页上的名字
    case license(String)
    case coinRecords
    case stardustRecords
    case editProfile
    /// 网络配置，focus 是设置搜索点进来时要闪的那一行
    case network(focus: String?)
    /// 网络配置里直连用的 Cloudflare 节点
    case cloudflare
    /// 网络配置里 App 代理的服务器
    case proxyServer
    /// 网络配置里一个站点测出来的每一步
    case siteCheck(CheckedSite)
}

/// 快捷功能里的一项，照网页首页"快捷功能区"的顺序排；needsLogin 为 true 的登录后才有；tab 不为 nil 的也能放在底部栏首页右边那一格，放在那里时这里不列出
public enum QuickTool: Hashable, CaseIterable, Sendable {
    case award, rulings, lottery, invite, providers, friends, imageHost

    var needsLogin: Bool {
        switch self {
        case .rulings, .invite, .imageHost: true
        case .award, .lottery, .providers, .friends: false
        }
    }

    /// 底部栏首页右边那一格放它时是哪一种
    var tab: SecondTab? { self == .award ? .award : nil }

    var title: String {
        switch self {
        case .award: "推荐阅读"
        case .rulings: "管理记录"
        case .lottery: "幸运抽奖"
        case .invite: "邀请好友"
        case .providers: "合作商家"
        case .friends: "友站链接"
        case .imageHost: "图床管理"
        }
    }

    /// 快捷功能页上这一行前面的线条图标
    var icon: Image {
        let name = switch self {
        case .award: "lineDiamond"
        case .rulings: "lineBalance"
        case .lottery: "lineRedeem"
        case .invite: "lineKey"
        case .providers: "lineHandshake"
        case .friends: "lineLink"
        case .imageHost: "linePhotoLibrary"
        }
        return Image(decorative: name, bundle: .module)
    }

    /// 现在能用的快捷功能：没登录时去掉要登录的，底部栏首页右边那一格放着的也去掉
    static func available(in forum: Forum) -> [QuickTool] {
        let loggedIn = forum.login.session.user != nil
        return allCases.filter { (loggedIn || !$0.needsLogin) && $0.tab != forum.settings.secondTab }
    }
}
