package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import java.util.Base64

/** 页面内嵌的 base64 JSON，即网页脚本里的 window.__config__ */
internal object PageConfig {
    private val TEMP_SCRIPT = Regex("<script id=\"temp-script\" type=\"application/json\">([^<]*)</script>")

    fun read(html: String): JsonObject? {
        val raw = TEMP_SCRIPT.find(html)?.groupValues?.get(1) ?: return null
        val decoded = runCatching { Base64.getMimeDecoder().decode(raw.trim()) }.getOrNull() ?: return null
        return parseJsonObject(String(decoded, Charsets.UTF_8))
    }

    fun pageInfo(config: JsonObject) = PageInfo((config["user"] as? JsonObject)?.toAccount(), config.categories())

    fun account(json: String): MyAccount? = parseJsonObject(json)?.toAccount()

    private fun JsonObject.categories(): List<Category> =
        (this["allCategory"] as? JsonArray).orEmpty().mapNotNull { item ->
            val category = item as? JsonObject ?: return@mapNotNull null
            val key = category.str("key") ?: return@mapNotNull null
            Category(
                key = key,
                name = category.str("cn_text") ?: key,
                adminOnly = category.bool("adminOnly") ?: false,
                inHome = category.truthy("showInIndex"),
                customizable = category.bool("customizable") ?: false,
            )
        }

    private fun JsonObject.toAccount(): MyAccount? {
        val uid = long("member_id") ?: return null
        return MyAccount(
            user = CurrentUser(uid, str("member_name"), int("rank") ?: 0, admin = bool("isAdmin") ?: false),
            balance = Balance(int("coin") ?: 0, int("stardust") ?: 0),
            collections = int("collectionCount") ?: 0,
            unread = Inbox.unreadCounts(this["unViewedCount"] as? JsonObject),
        )
    }
}
