package com.coderzoe.seekx.feature.account

/** 设置搜索点一项去哪：留在"我"页、那一行闪一下；或者打开一页 */
internal sealed interface SettingPlace {
    data class Here(val row: String) : SettingPlace

    data class There(val entry: AccountEntry) : SettingPlace
}

/** 一项设置归在"我"页的哪一行下面，结果前面的图标块照那一行；Account 是头部和账号这几项（签到、编辑资料、切换账号这些） */
internal enum class SettingGroup { Collections, History, Blocks, Tools, General, Notifications, Security, Appearance, Network, Cache, About, Account }

/**
 * 设置搜索里的一项：title 是它在页面上的标题，要闪的那一行按它找，改页面上的标题时这里一起改；path 是它在哪；aliases 是别的叫法，只用来搜；
 * needsLogin 为 true 的没登录时搜不到；tool 不为 null 的是快捷功能里的一项，它不能用时搜不到
 */
internal class SettingItem(
    val title: String,
    val path: String,
    val group: SettingGroup,
    val place: SettingPlace,
    val aliases: List<String> = emptyList(),
    val needsLogin: Boolean = false,
    val tool: QuickTool? = null,
)

private fun here(title: String, group: SettingGroup, vararg aliases: String, needsLogin: Boolean = false) =
    SettingItem(title, "我", group, SettingPlace.Here(title), aliases.toList(), needsLogin)

private fun page(title: String, path: String, group: SettingGroup, entry: AccountEntry, vararg aliases: String, needsLogin: Boolean = false) =
    SettingItem(title, path, group, SettingPlace.There(entry), aliases.toList(), needsLogin)

private fun tool(title: String, tool: QuickTool, vararg aliases: String) =
    SettingItem(title, "快捷功能", SettingGroup.Tools, SettingPlace.There(AccountEntry.Tool(tool)), aliases.toList(), tool.needsLogin, tool)

/** 能搜到的设置，照"我"页从上到下、页面里从上到下的顺序；加设置、改标题时一起改 */
private val SETTINGS: List<SettingItem> = listOf(
    page("签到", "我", SettingGroup.Account, AccountEntry.CheckIn(), "每日签到", "签到榜", "排行榜", needsLogin = true),
    page("签到方式", "签到", SettingGroup.Account, AccountEntry.CheckIn("签到方式"), "自动签到", "试试手气", "鸡腿 x 5", needsLogin = true),
    page("编辑资料", "我 › 自己的主页", SettingGroup.Account, AccountEntry.EditProfile, "资料", "头像", "签名", "简介", "Bio", "Readme", needsLogin = true),
    page("鸡腿记录", "我 › 自己的主页", SettingGroup.Account, AccountEntry.CoinRecords, "鸡腿", needsLogin = true),
    page("星辰记录", "我 › 自己的主页", SettingGroup.Account, AccountEntry.StardustRecords, "星辰", needsLogin = true),
    page("收藏", "我", SettingGroup.Collections, AccountEntry.Collections, "收藏夹", "书签", needsLogin = true),
    page("浏览历史", "我", SettingGroup.History, AccountEntry.History, "历史", "足迹", "看过"),
    page("屏蔽", "我", SettingGroup.Blocks, AccountEntry.Blocks, "黑名单", "拉黑"),
    page("快捷功能", "我", SettingGroup.Tools, AccountEntry.QuickTools, "工具"),
    tool("管理记录", QuickTool.Rulings, "处罚", "管理"),
    tool("幸运抽奖", QuickTool.Lottery, "抽奖", "开奖"),
    tool("邀请好友", QuickTool.Invite, "邀请码", "邀请"),
    tool("合作商家", QuickTool.Providers, "商家", "服务商"),
    tool("友站链接", QuickTool.Friends, "友站", "友链"),
    tool("图床管理", QuickTool.ImageHost, "图床", "NodeImage", "图片"),
    page("通用设置", "我", SettingGroup.General, AccountEntry.GeneralSettings(), "设置"),
    page("首页显示的版块", "通用设置", SettingGroup.General, AccountEntry.GeneralSettings(), "版块", "分区", needsLogin = true),
    page("标出看过的帖子", "通用设置 › 显示", SettingGroup.General, AccountEntry.GeneralSettings("标出看过的帖子"), "已读", "看过"),
    page("楼层作者的等级", "通用设置 › 显示", SettingGroup.General, AccountEntry.GeneralSettings("楼层作者的等级"), "等级", "Lv"),
    page("楼层签名", "通用设置 › 显示", SettingGroup.General, AccountEntry.GeneralSettings("楼层签名"), "签名"),
    page("隐藏高权限帖", "通用设置 › 过滤", SettingGroup.General, AccountEntry.GeneralSettings("隐藏高权限帖"), "阅读等级", "权限"),
    page("不显示置顶帖", "通用设置 › 过滤", SettingGroup.General, AccountEntry.GeneralSettings("不显示置顶帖"), "置顶"),
    page("屏蔽的人的回复", "通用设置 › 过滤", SettingGroup.General, AccountEntry.GeneralSettings("屏蔽的人的回复"), "屏蔽", "回复", needsLogin = true),
    page("草稿", "通用设置 › 编辑", SettingGroup.General, AccountEntry.GeneralSettings("草稿"), "草稿箱", "自动保存"),
    page("消息通知", "我", SettingGroup.Notifications, AccountEntry.Notifications(), "通知", "提醒", "推送", needsLogin = true),
    page("评论和@", "消息通知", SettingGroup.Notifications, AccountEntry.Notifications("评论和@"), "评论", "回复", "提到", needsLogin = true),
    page("私信", "消息通知", SettingGroup.Notifications, AccountEntry.Notifications("私信"), "聊天", needsLogin = true),
    page("赞和鸡腿", "消息通知", SettingGroup.Notifications, AccountEntry.Notifications("赞和鸡腿"), "点赞", "投喂", needsLogin = true),
    page("关注的人", "消息通知", SettingGroup.Notifications, AccountEntry.Notifications("关注的人"), "关注", needsLogin = true),
    page("系统通知", "消息通知", SettingGroup.Notifications, AccountEntry.Notifications("系统通知"), needsLogin = true),
    page("铃声、横幅和锁屏", "消息通知", SettingGroup.Notifications, AccountEntry.Notifications("铃声、横幅和锁屏"), "铃声", "声音", "横幅", "锁屏", "震动", needsLogin = true),
    page("Telegram 提醒", "消息通知", SettingGroup.Notifications, AccountEntry.Notifications("Telegram 提醒"), "TG", "电报", needsLogin = true),
    page("账号与安全", "我", SettingGroup.Security, AccountEntry.Security, "安全", needsLogin = true),
    page("修改密码", "账号与安全", SettingGroup.Security, AccountEntry.ChangePassword, "密码", "改密码", needsLogin = true),
    page("两步验证", "账号与安全", SettingGroup.Security, AccountEntry.TwoFactor, "2FA", "验证器", "二次验证", needsLogin = true),
    page("邮箱", "账号与安全", SettingGroup.Security, AccountEntry.Email, "邮件", "换邮箱", needsLogin = true),
    page("Telegram", "账号与安全", SettingGroup.Security, AccountEntry.Telegram, "TG", "电报", "绑定", needsLogin = true),
    page("最近登录", "账号与安全", SettingGroup.Security, AccountEntry.SignInHistory, "登录记录", "登录设备", "IP", needsLogin = true),
    here("外观", SettingGroup.Appearance, "深色", "浅色", "夜间", "暗色", "主题"),
    page("网络配置", "我", SettingGroup.Network, AccountEntry.Network(), "网络", "代理", "VPN", "梯子"),
    page("免代理直连", "网络配置", SettingGroup.Network, AccountEntry.Network("免代理直连"), "直连", "ECH"),
    page("App 代理", "网络配置", SettingGroup.Network, AccountEntry.Network("App 代理"), "代理", "SOCKS5", "HTTP"),
    page("系统网络", "网络配置", SettingGroup.Network, AccountEntry.Network("系统网络"), "VPN", "系统代理"),
    page("Cloudflare 地址", "网络配置 › 免代理直连", SettingGroup.Network, AccountEntry.CloudflareAddress, "节点", "CF", "优选", "寻找更快的地址"),
    page("代理服务器", "网络配置 › App 代理", SettingGroup.Network, AccountEntry.ProxyServer, "代理地址", "端口"),
    page("测试连接", "网络配置", SettingGroup.Network, AccountEntry.Network("测试连接"), "测速", "连不上", "检测"),
    here("清空缓存", SettingGroup.Cache, "缓存", "存储", "空间", "清理"),
    page("关于", "我", SettingGroup.About, AccountEntry.About(), "版本"),
    page("检查更新", "关于", SettingGroup.About, AccountEntry.About("检查更新"), "更新", "新版本", "升级"),
    page("鼓励一下", "关于", SettingGroup.About, AccountEntry.About("鼓励一下"), "评分", "好评"),
    page("问题反馈", "关于", SettingGroup.About, AccountEntry.About("问题反馈"), "反馈", "联系开发者", "建议", needsLogin = true),
    page("源码仓库", "关于", SettingGroup.About, AccountEntry.About("源码仓库"), "源码", "GitHub", "开源"),
    page("关于 NodeSeek", "关于", SettingGroup.About, AccountEntry.AboutNodeSeek, "NodeSeek", "社区规则", "联系站长"),
    page("隐私政策", "关于", SettingGroup.About, AccountEntry.Privacy, "隐私"),
    page("开源许可", "关于", SettingGroup.About, AccountEntry.Licenses, "许可证", "开源"),
    here("切换账号", SettingGroup.Account, "多账号", "添加账号", "移除账号", needsLogin = true),
    here("退出登录", SettingGroup.Account, "登出", "退出", needsLogin = true),
)

/** 现在能搜到的设置：没登录时没有要登录的，快捷功能里只有 tools 里的 */
internal fun searchableSettings(loggedIn: Boolean, tools: List<QuickTool>): List<SettingItem> =
    SETTINGS.filter { (loggedIn || !it.needsLogin) && (it.tool == null || it.tool in tools) }

/**
 * 在 items 里搜 query（不分大小写）：标题里有的排前面（标题开头就是的再往前），只有别名对上的排后面，同一档照清单的顺序；
 * 空的 query 什么也不给
 */
internal fun searchSettings(items: List<SettingItem>, query: String): List<SettingItem> {
    val words = query.trim()
    if (words.isEmpty()) return emptyList()
    fun rank(item: SettingItem): Int? = when {
        item.title.startsWith(words, ignoreCase = true) -> 0
        item.title.contains(words, ignoreCase = true) -> 1
        item.aliases.any { it.contains(words, ignoreCase = true) } -> 2
        else -> null
    }
    return items.mapNotNull { item -> rank(item)?.let { item to it } }.sortedBy { it.second }.map { it.first }
}
