package com.coderzoe.seekx.feature.account

/** "我"页上的入口和设置搜索能打开的页；focus 是打开后要闪一下的那一行的标题，从设置搜索点进来时才有 */
sealed interface AccountEntry {
    /** 登录页：uid 是要重新登录的账号，添加账号时为 null；note 是打开时要告诉用户的话 */
    data class Login(val uid: Long? = null, val note: String? = null) : AccountEntry

    /** 自己的主页 */
    data class Profile(val uid: Long, val name: String?) : AccountEntry

    data object Collections : AccountEntry
    data object History : AccountEntry
    data object Blocks : AccountEntry
    data class CheckIn(val focus: String? = null) : AccountEntry
    data object QuickTools : AccountEntry

    /** 快捷功能里的一项 */
    data class Tool(val tool: QuickTool) : AccountEntry
    data class GeneralSettings(val focus: String? = null) : AccountEntry
    data class Network(val focus: String? = null) : AccountEntry
    data object CloudflareAddress : AccountEntry
    data object ProxyServer : AccountEntry
    data class Notifications(val focus: String? = null) : AccountEntry
    data object Security : AccountEntry
    data object ChangePassword : AccountEntry
    data object TwoFactor : AccountEntry
    data object Email : AccountEntry
    data object Telegram : AccountEntry
    data object SignInHistory : AccountEntry
    data class About(val focus: String? = null) : AccountEntry
    data object AboutNodeSeek : AccountEntry
    data object Privacy : AccountEntry
    data object Licenses : AccountEntry
    data object EditProfile : AccountEntry
    data object CoinRecords : AccountEntry
    data object StardustRecords : AccountEntry
}
