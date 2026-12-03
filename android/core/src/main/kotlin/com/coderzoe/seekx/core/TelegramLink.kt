package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/** 网页设置页"联系方式"里的 Telegram：绑定以后有未读消息时站点的 Telegram 机器人会提醒；地址、提示和取授权的做法都照网页 */
internal object TelegramLink {
    val BOT_ID_URL = siteApi("/api/telegram/botid")
    val ACCOUNT_URL = siteApi("/api/account/telegram")
    private const val BIND_PATH = "/api/account/bind-telegram"
    private const val UNBIND_PATH = "/api/account/unbind-telegram"

    /** 网页绑定时加载的 Telegram 登录组件 */
    private const val WIDGET_URL = "https://telegram.org/js/telegram-widget.js?21"

    /** 网页要的权限：让机器人能给用户发消息 */
    private const val REQUEST_ACCESS = "write"

    const val BIND_FAILED = "绑定失败"
    const val BOUND = "绑定成功"
    const val UNBOUND = "解绑成功"
    private const val UNBIND_FAILED = "解绑失败"
    private const val ACCOUNT_FAILED = "获取绑定的telegram信息失败"

    /** 设置页内嵌的登录信息里绑没绑 Telegram，和网页一样看 telegram_id 有没有值 */
    fun bound(config: JsonObject): Boolean = (config["user"] as? JsonObject)?.truthy("telegram_id") ?: false

    /** 机器人的编号，原样交给登录组件 */
    fun botId(text: String): String =
        (Responses.accepted(text, BIND_FAILED)["botId"] as? JsonPrimitive)?.content?.takeIf { it.isNotBlank() } ?: throw SiteRefusal(BIND_FAILED)

    /** 绑定的 Telegram 账号的名字：名和姓连起来，没有姓时只有名 */
    fun name(text: String): String {
        val detail = Responses.accepted(text, ACCOUNT_FAILED)["telegramDetail"] as? JsonObject ?: throw UnreadableReply()
        return listOfNotNull(detail.str("first_name"), detail.str("last_name")).joinToString(" ").trim()
    }

    /** 登录组件给的授权数据原样交给站点，authData 是组件回调里那个对象的 JSON */
    fun bindRequest(authData: String) = SiteRequest(BIND_PATH, authData)

    fun bindAccepted(text: String) {
        Responses.accepted(text, BIND_FAILED)
    }

    fun unbindRequest() = SiteRequest(UNBIND_PATH, null)

    fun unbindAccepted(text: String) {
        Responses.accepted(text, UNBIND_FAILED)
    }

    /**
     * 在站点网页里跑：照网页加载 Telegram 登录组件，用机器人 botId 弹出 Telegram 的授权页，
     * 拿到授权数据时调 bridge.done(授权数据的 JSON)，没拿到（用户没同意、关掉了、组件没加载出来）时调 bridge.failed()
     */
    fun authScript(bridge: String, botId: String): String = """
        (() => {
            const fail = () => $bridge.failed();
            const script = document.createElement('script');
            script.src = '$WIDGET_URL';
            script.onerror = fail;
            script.onload = () => {
                try {
                    Telegram.Login.auth({ bot_id: ${JsonPrimitive(botId)}, request_access: '$REQUEST_ACCESS' }, (data) => data ? $bridge.done(JSON.stringify(data)) : fail());
                } catch (e) {
                    fail();
                }
            };
            document.body.append(script);
        })();
    """.trimIndent()
}
