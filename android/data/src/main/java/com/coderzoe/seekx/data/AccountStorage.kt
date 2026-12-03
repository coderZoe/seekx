package com.coderzoe.seekx.data

import android.content.Context
import android.content.SharedPreferences
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** 每个身份那一块的名字开头 */
private const val PREFIX = "account-"

/** 没登录的身份的那一块 */
private const val GUEST = PREFIX + "guest"

/** 属于账号的本机数据，每个身份一块、按 uid 分开，没登录也算一个身份；功能只从这里拿那个身份的一块，退出登录不删 */
internal class AccountStorage(private val context: Context, private val sessionStore: SessionStore, private val scope: CoroutineScope) {
    /** 当前账号的设置，没登录时为 null */
    fun preferences(): SharedPreferences? = sessionStore.identity.uid?.let(::preferencesOf)

    fun preferencesOf(uid: Long): SharedPreferences = context.getSharedPreferences(name(uid), Context.MODE_PRIVATE)

    /** 这个账号的一个缓存文件 */
    fun cacheFile(uid: Long, fileName: String): File = File(File(context.cacheDir, name(uid)).apply { mkdirs() }, fileName)

    /** 这个身份的一个数据文件，uid 为 null 是没登录的身份 */
    fun dataFile(uid: Long?, fileName: String): File = File(File(context.filesDir, uid?.let(::name) ?: GUEST).apply { mkdirs() }, fileName)

    /** 所有身份名叫 fileName 的数据文件，不管存不存在 */
    fun dataFilesNamed(fileName: String): List<File> = identityFolders(context.filesDir).map { File(it, fileName) }

    /** 所有账号名叫 fileName 的缓存文件，不管存不存在 */
    fun cacheFilesNamed(fileName: String): List<File> = identityFolders(context.cacheDir).map { File(it, fileName) }

    /** 按账号记在本机的一个值，见 [AccountValue] */
    fun <T> value(loggedOut: T, read: (SharedPreferences) -> T, write: (SharedPreferences.Editor, T) -> Unit) = AccountValue(this, loggedOut, read, write)

    /** 按账号记在本机的一个开关 */
    fun flag(key: String, default: Boolean) = value(default, { it.getBoolean(key, default) }) { editor, value -> editor.putBoolean(key, value) }

    /** 按账号记在本机的一段文字，没记过时为 null */
    fun text(key: String) = value<String?>(null, { it.getString(key, null) }) { editor, value -> editor.putString(key, value) }

    /** 换了身份时调 onChange，参数是现在登录的账号，没登录时为 null */
    fun followAccount(onChange: (uid: Long?) -> Unit) {
        sessionStore.followIdentity(scope) { onChange(it.uid) }
    }

    private fun name(uid: Long) = "$PREFIX$uid"

    private fun identityFolders(root: File): List<File> = root.listFiles { file -> file.isDirectory && file.name.startsWith(PREFIX) }.orEmpty().toList()
}

/** 按账号记在本机的一个值：换账号时换成那个账号记着的；没登录时是 loggedOut，改了也不记 */
internal class AccountValue<T>(
    private val storage: AccountStorage,
    private val loggedOut: T,
    private val read: (SharedPreferences) -> T,
    private val write: (SharedPreferences.Editor, T) -> Unit,
) {
    private val current = MutableStateFlow(loggedOut)
    val state: StateFlow<T> = current

    init {
        storage.followAccount { uid -> current.value = uid?.let(::of) ?: loggedOut }
    }

    /** uid 这个账号记着的值 */
    fun of(uid: Long): T = read(storage.preferencesOf(uid))

    fun set(value: T) {
        current.value = value
        storage.preferences()?.edit()?.also { write(it, value) }?.apply()
    }
}
