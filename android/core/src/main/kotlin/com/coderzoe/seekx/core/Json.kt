package com.coderzoe.seekx.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.longOrNull
import java.time.Instant

/** 解析 JSON 对象，内容不是对象时返回 null */
internal fun parseJsonObject(text: String): JsonObject? =
    runCatching { Json.parseToJsonElement(text) as? JsonObject }.getOrNull()

internal fun JsonObject.str(key: String) = (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content

/** 键对应的数字、字符串或真假写成的文字（数字照原样写）；null、对象和数组为 null */
internal fun JsonObject.text(key: String) = this[key]?.text()

/** 数字、字符串或真假写成的文字；null、对象和数组为 null（JsonNull 也是 JsonPrimitive，它的 content 是 "null"，不能直接取） */
internal fun JsonElement.text(): String? = (this as? JsonPrimitive)?.takeUnless { it is JsonNull }?.content
internal fun JsonObject.int(key: String) = (this[key] as? JsonPrimitive)?.intOrNull
internal fun JsonObject.long(key: String) = (this[key] as? JsonPrimitive)?.longOrNull
internal fun JsonObject.bool(key: String) = (this[key] as? JsonPrimitive)?.booleanOrNull

/** 键对应的值当成真假，和网页脚本直接拿它来判断一样：没有、null、false、0、空字符串是假，其余是真 */
internal fun JsonObject.truthy(key: String): Boolean {
    val value = this[key] ?: return false
    return when {
        value is JsonNull -> false
        value !is JsonPrimitive -> true
        value.isString -> value.content.isNotEmpty()
        else -> value.booleanOrNull ?: value.doubleOrNull?.let { it != 0.0 && !it.isNaN() } ?: true
    }
}

/** 键对应的时间，站点按 ISO 8601 写，没有或读不懂时为 null */
internal fun JsonObject.time(key: String): Instant? = str(key)?.let(::parseInstant)

/** 接口里的开关值是 0 和 1 */
internal fun JsonObject.flag(key: String) = (int(key) ?: 0) != 0

/** 站点按 ISO 8601 写的时间，读不懂时为 null */
internal fun parseInstant(text: String): Instant? = runCatching { Instant.parse(text) }.getOrNull()

/** 键对应的数组里的对象，没有这个键或不是数组时为空 */
internal fun JsonObject.items(key: String): List<JsonObject> = (this[key] as? JsonArray).orEmpty().filterIsInstance<JsonObject>()
