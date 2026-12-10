import SeekXUI
import SwiftUI

/// 设置搜索点一项去哪：留在"我"页、那一行闪一下；或者打开一页
enum SettingPlace: Hashable {
    case here(row: String)
    case there(AccountEntry)
}

/// 一项设置归在"我"页的哪一行下面，结果前面的图标块照那一行；account 是头部和账号这几项（签到、切换账号这些）
enum SettingGroup {
    case collections, history, blocks, tools, general, notifications, security, appearance, network, cache, about, account

    /// "我"页那一行前面的图标块，设置搜索的结果照它所在那一组用同一个
    @ViewBuilder
    var tile: some View {
        switch self {
        case .collections: TileIcon(Image(decorative: "rowStar", bundle: .module), accent: Theme.amberAccent)
        case .history: TileIcon(Image(decorative: "rowHistory", bundle: .module), accent: Theme.purpleAccent)
        case .blocks: TileIcon(Image(icon: .block), accent: Theme.redAccent)
        case .tools: TileIcon(Image(decorative: "rowWidgets", bundle: .module), accent: Theme.blueAccent)
        case .general: TileIcon(Image(decorative: "rowTune", bundle: .module), accent: Theme.indigoAccent)
        case .notifications: TileIcon(Image(decorative: "rowNotifications", bundle: .module), accent: Theme.redAccent)
        case .security: TileIcon(Image(decorative: "rowShield", bundle: .module), accent: Theme.tealAccent)
        case .appearance: TileIcon(Image(decorative: "rowContrast", bundle: .module), accent: Theme.indigoAccent)
        case .network: TileIcon(Image(decorative: "rowLanguage", bundle: .module), accent: Theme.greenAccent)
        case .cache: TileIcon(Image(decorative: "rowClean", bundle: .module), accent: Theme.greyAccent)
        case .about: TileIcon(Image(decorative: "rowInfo", bundle: .module), accent: Theme.slateAccent)
        case .account: TileIcon(Image(icon: .personFilled), accent: Theme.primary)
        }
    }
}

/// 设置搜索里的一项：title 是它在页面上的标题，要闪的那一行按它找，改页面上的标题时这里一起改；path 是它在哪；aliases 是别的叫法，只用来搜；
/// needsLogin 为 true 的没登录时搜不到；tool 不为 nil 的是快捷功能里的一项，它不能用时搜不到
struct SettingItem: Identifiable {
    let title: String
    let path: String
    let group: SettingGroup
    let place: SettingPlace
    var aliases: [String] = []
    var needsLogin = false
    var tool: QuickTool?

    var id: String { "\(path)/\(title)" }

    static func here(_ title: String, _ group: SettingGroup, _ aliases: String..., needsLogin: Bool = false) -> SettingItem {
        SettingItem(title: title, path: "我", group: group, place: .here(row: title), aliases: aliases, needsLogin: needsLogin)
    }

    static func page(_ title: String, _ path: String, _ group: SettingGroup, _ entry: AccountEntry, _ aliases: String..., needsLogin: Bool = false) -> SettingItem {
        SettingItem(title: title, path: path, group: group, place: .there(entry), aliases: aliases, needsLogin: needsLogin)
    }

    static func tool(_ tool: QuickTool, _ aliases: String...) -> SettingItem {
        SettingItem(title: tool.title, path: "快捷功能", group: .tools, place: .there(.tool(tool)), aliases: aliases, needsLogin: tool.needsLogin, tool: tool)
    }
}

/// 能搜到的设置，照"我"页从上到下、页面里从上到下的顺序；加设置、改标题时一起改
let settingItems: [SettingItem] = [
    .page("签到", "我", .account, .checkIn(focus: nil), "每日签到", "签到榜", "排行榜", needsLogin: true),
    .page("签到方式", "签到", .account, .checkIn(focus: "签到方式"), "自动签到", "试试手气", "鸡腿 x 5", needsLogin: true),
    .page("编辑资料", "我 › 自己的主页", .account, .editProfile, "资料", "头像", "签名", "简介", "Bio", "Readme", needsLogin: true),
    .page("鸡腿记录", "我 › 自己的主页", .account, .coinRecords, "鸡腿", needsLogin: true),
    .page("星辰记录", "我 › 自己的主页", .account, .stardustRecords, "星辰", needsLogin: true),
    .page("收藏", "我", .collections, .collections, "收藏夹", "书签", needsLogin: true),
    .page("浏览历史", "我", .history, .history, "历史", "足迹", "看过"),
    .page("屏蔽", "我", .blocks, .blocks, "黑名单", "拉黑"),
    .page("快捷功能", "我", .tools, .quickTools, "工具"),
    .tool(.award, "精品", "精华"),
    .tool(.rulings, "处罚", "管理"),
    .tool(.lottery, "抽奖", "开奖"),
    .tool(.invite, "邀请码", "邀请"),
    .tool(.providers, "商家", "服务商"),
    .tool(.friends, "友站", "友链"),
    .tool(.imageHost, "图床", "NodeImage", "图片"),
    .page("通用设置", "我", .general, .generalSettings(focus: nil), "设置"),
    .page("首页显示的版块", "通用设置", .general, .generalSettings(focus: nil), "版块", "分区", needsLogin: true),
    .page("标出看过的帖子", "通用设置 › 显示", .general, .generalSettings(focus: "标出看过的帖子"), "已读", "看过"),
    .page("楼层作者的等级", "通用设置 › 显示", .general, .generalSettings(focus: "楼层作者的等级"), "等级", "Lv"),
    .page("楼层签名", "通用设置 › 显示", .general, .generalSettings(focus: "楼层签名"), "签名"),
    .page("底部栏", "通用设置 › 显示", .general, .generalSettings(focus: "底部栏"), "推荐阅读", "邮箱", "标签"),
    .page("隐藏高权限帖", "通用设置 › 过滤", .general, .generalSettings(focus: "隐藏高权限帖"), "阅读等级", "权限"),
    .page("不显示置顶帖", "通用设置 › 过滤", .general, .generalSettings(focus: "不显示置顶帖"), "置顶"),
    .page("屏蔽的人的回复", "通用设置 › 过滤", .general, .generalSettings(focus: "屏蔽的人的回复"), "屏蔽", "回复", needsLogin: true),
    .page("草稿", "通用设置 › 编辑", .general, .generalSettings(focus: "草稿"), "草稿箱", "自动保存"),
    .page("消息通知", "我", .notifications, .notifications(focus: nil), "通知", "提醒", "推送", needsLogin: true),
    .page("评论和@", "消息通知", .notifications, .notifications(focus: "评论和@"), "评论", "回复", "提到", needsLogin: true),
    .page("私信", "消息通知", .notifications, .notifications(focus: "私信"), "聊天", needsLogin: true),
    .page("赞和鸡腿", "消息通知", .notifications, .notifications(focus: "赞和鸡腿"), "点赞", "投喂", needsLogin: true),
    .page("关注的人", "消息通知", .notifications, .notifications(focus: "关注的人"), "关注", needsLogin: true),
    .page("系统通知", "消息通知", .notifications, .notifications(focus: "系统通知"), needsLogin: true),
    .page("铃声、横幅和锁屏", "消息通知", .notifications, .notifications(focus: "铃声、横幅和锁屏"), "铃声", "声音", "横幅", "锁屏", "震动", needsLogin: true),
    .page("Telegram 提醒", "消息通知", .notifications, .notifications(focus: "Telegram 提醒"), "TG", "电报", needsLogin: true),
    .page("账号与安全", "我", .security, .security, "安全", needsLogin: true),
    .page("修改密码", "账号与安全", .security, .changePassword, "密码", "改密码", needsLogin: true),
    .page("两步验证", "账号与安全", .security, .twoFactor, "2FA", "验证器", "二次验证", needsLogin: true),
    .page("邮箱", "账号与安全", .security, .email, "邮件", "换邮箱", needsLogin: true),
    .page("Telegram", "账号与安全", .security, .telegram, "TG", "电报", "绑定", needsLogin: true),
    .page("最近登录", "账号与安全", .security, .signInHistory, "登录记录", "登录设备", "IP", needsLogin: true),
    .here("外观", .appearance, "深色", "浅色", "夜间", "暗色", "主题"),
    .page("网络配置", "我", .network, .network(focus: nil), "网络", "代理", "VPN", "梯子"),
    .page("免代理直连", "网络配置", .network, .network(focus: "免代理直连"), "直连", "ECH"),
    .page("App 代理", "网络配置", .network, .network(focus: "App 代理"), "代理", "SOCKS5", "HTTP"),
    .page("系统网络", "网络配置", .network, .network(focus: "系统网络"), "VPN", "系统代理"),
    .page("Cloudflare 地址", "网络配置 › 免代理直连", .network, .cloudflare, "节点", "CF", "优选", "寻找更快的地址"),
    .page("代理服务器", "网络配置 › App 代理", .network, .proxyServer, "代理地址", "端口"),
    .page("测试连接", "网络配置", .network, .network(focus: "测试连接"), "测速", "连不上", "检测"),
    .here("清空缓存", .cache, "缓存", "存储", "空间", "清理"),
    .page("关于", "我", .about, .about(focus: nil), "版本"),
    .page("问题反馈", "关于", .about, .about(focus: "问题反馈"), "反馈", "联系开发者", "建议", needsLogin: true),
    .page("源码仓库", "关于", .about, .about(focus: "源码仓库"), "源码", "GitHub", "开源"),
    .page("关于 NodeSeek", "关于", .about, .aboutNodeSeek, "NodeSeek", "社区规则", "联系站长"),
    .page("隐私政策", "关于", .about, .privacy, "隐私"),
    .page("开源许可", "关于", .about, .licenses, "许可证", "开源"),
    .here("切换账号", .account, "多账号", "添加账号", "移除账号", needsLogin: true),
    .here("退出登录", .account, "登出", "退出", needsLogin: true),
]

/// 在 items 里搜 query（不分大小写）：标题里有的排前面（标题开头就是的再往前），只有别名对上的排后面，同一档照清单的顺序；空的 query 什么也不给
func searchSettings(_ items: [SettingItem], _ query: String) -> [SettingItem] {
    let words = query.trimmingCharacters(in: .whitespaces)
    guard !words.isEmpty else { return [] }
    func rank(_ item: SettingItem) -> Int? {
        if item.title.range(of: words, options: [.caseInsensitive, .anchored]) != nil { return 0 }
        if item.title.range(of: words, options: .caseInsensitive) != nil { return 1 }
        if item.aliases.contains(where: { $0.range(of: words, options: .caseInsensitive) != nil }) { return 2 }
        return nil
    }
    return items.enumerated()
        .compactMap { index, item in rank(item).map { (item, $0, index) } }
        .sorted { ($0.1, $0.2) < ($1.1, $1.2) }
        .map(\.0)
}
