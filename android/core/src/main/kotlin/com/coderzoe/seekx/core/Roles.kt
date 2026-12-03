package com.coderzoe.seekx.core

import kotlinx.serialization.json.JsonObject

/** 站点给的身份称号；kind 是网页上专门配了颜色的那几种身份之一，别的为 null */
data class Role(val text: String, val kind: RoleKind?)

/** 网页样式表里专门配了颜色的身份，key 是站点数据里的身份名 */
enum class RoleKind(internal val key: String) {
    Owner("creater"),
    Admin("admin"),
    Developer("dev"),
    Provider("provider"),
    AiService("ai-service"),
    IspService("isp-service"),
    Agency("agency"),
    Partner("partner"),
    ChannelOwner("channel-owner"),
    BlogOwner("blog-owner"),
    Arrange("arrange"),
    Recycler("recycler"),
    Fraud("fraud"),
    Banned("banned"),
    Suspend("suspend"),
}

/** 站点数据里的身份列表，没有显示文字的不要 */
internal fun parseRoles(items: List<JsonObject>): List<Role> = items.mapNotNull { item ->
    val text = item.str("display_text")?.takeIf(String::isNotBlank) ?: return@mapNotNull null
    val name = item.str("name")
    Role(text, RoleKind.entries.firstOrNull { it.key == name })
}
