package com.coderzoe.seekx.data

import android.content.Context
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json

private const val FILE_NAME = "credentials"
private const val ENTRY_PREFIX = "login-"

/** 记住的账号密码 */
@Serializable
data class Credentials(val username: String, val password: String) {
    override fun toString() = "Credentials(***)"
}

/** 本机加密保存记住的账号密码，每个账号一份 */
internal class CredentialStore(context: Context) {
    private val secrets = SecretStore(context, FILE_NAME)

    /** uid 这个账号记住的账号密码；保存的内容读不出来时当作没有记住 */
    fun load(uid: Long): Credentials? {
        val stored = secrets.get(entry(uid)) ?: return null
        return try {
            Json.decodeFromString(Credentials.serializer(), stored)
        } catch (e: SerializationException) {
            Diagnostics.failed("读记住的账号", e)
            null
        }
    }

    fun save(uid: Long, credentials: Credentials) {
        secrets.put(entry(uid), Json.encodeToString(Credentials.serializer(), credentials))
    }

    fun clear(uid: Long) {
        secrets.remove(entry(uid))
    }

    /** uid 这个账号的密码改成了 password：记住了它的账号密码时换成新密码，没记住时不动 */
    fun passwordChanged(uid: Long, password: String) {
        val saved = load(uid) ?: return
        save(uid, saved.copy(password = password))
    }

    private fun entry(uid: Long) = ENTRY_PREFIX + uid
}
