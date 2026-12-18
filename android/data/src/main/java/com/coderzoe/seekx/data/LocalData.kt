package com.coderzoe.seekx.data

import android.content.Context
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerializationException
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonDecoder

/**
 * 升级本机数据的每一步，第 n 项把第 n 版的数据升到第 n+1 版。
 * 加字段、加设置、加选项不用加步骤（读的时候宽容）；改名、改结构、改含义、删掉后要清理时，在末尾加一步。
 * 每一步都要能重复执行：做到一半 app 被结束，下次启动会从这一步重新做
 */
private val UPGRADES: List<(Context) -> Unit> = emptyList()

/** 本机数据现在的格式版本，第一次发版时是 1 */
private val CURRENT_VERSION = UPGRADES.size + 1

/** 记版本号的那一块，和里面的键 */
private const val PREFERENCES = "local_data"
private const val VERSION_KEY = "version"

/**
 * 把本机数据升到现在的格式，要在读任何本机数据之前调：没有版本号的是新装的，直接记成现在的版本；
 * 旧的从它那一版起一步步升，每做完一步就记下；比现在新的（装回了旧版）什么都不动
 */
internal fun upgradeLocalData(context: Context) {
    val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
    var version = preferences.getInt(VERSION_KEY, 0)
    if (version == 0) {
        preferences.edit().putInt(VERSION_KEY, CURRENT_VERSION).commit()
        return
    }
    while (version < CURRENT_VERSION) {
        UPGRADES[version - 1](context)
        version++
        preferences.edit().putInt(VERSION_KEY, version).commit()
    }
}

/**
 * 存在本机的 JSON 都用它读写：读到不认识的字段跳过，老版本存的数据里可能还留着后来删掉的字段。
 * 存的类后来加的字段必须带默认值，老数据里没有时用它；属性名就是文件里的名字，改属性名时用 @SerialName 留住原名
 */
internal val LocalJson = Json { ignoreUnknownKeys = true }

/** 存在本机的一列互不相干的记录：一条一条读，读不出的那条跳过并记一笔，其余照常；整份不是一列时照样报错 */
internal open class LenientList<T>(private val item: KSerializer<T>) : KSerializer<List<T>> {
    private val list = ListSerializer(item)

    override val descriptor: SerialDescriptor = list.descriptor

    override fun serialize(encoder: Encoder, value: List<T>) = list.serialize(encoder, value)

    override fun deserialize(decoder: Decoder): List<T> {
        val json = decoder as JsonDecoder
        val items = json.decodeJsonElement() as? JsonArray ?: throw SerializationException("存的不是一列记录")
        return items.mapNotNull { element ->
            try {
                json.json.decodeFromJsonElement(item, element)
            } catch (e: SerializationException) {
                Diagnostics.failed("读本机的一条记录", e)
                null
            }
        }
    }
}
