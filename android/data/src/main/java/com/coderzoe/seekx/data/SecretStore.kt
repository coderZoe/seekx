package com.coderzoe.seekx.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.ProviderException
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

private const val KEY_STORE = "AndroidKeyStore"
/** 系统密钥库里这把密钥的名字，app 所有本机加密的数据共用它，账号密码和图床密钥都是 */
private const val KEY_ALIAS = "local-secrets"
private const val TRANSFORMATION = "AES/GCM/NoPadding"
private const val TAG_BITS = 128
private const val IV_BYTES = 12

/** 本机加密保存的文字：用系统密钥库里不能导出的密钥加密，文件里只有密文 */
internal class SecretStore(context: Context, fileName: String) {
    private val preferences = context.getSharedPreferences(fileName, Context.MODE_PRIVATE)

    /**
     * 存的这一项，没存时为 null。永远解不开的（加密它的密钥已经没了、存的不是完整的密文）清掉，当作没存；
     * 系统密钥库一时出错时这次读不到，返回 null，但不删
     */
    fun get(entry: String): String? {
        val stored = preferences.getString(entry, null) ?: return null
        return try {
            decrypt(stored)
        } catch (e: AEADBadTagException) {
            forget(entry, e)
        } catch (e: IllegalArgumentException) {
            forget(entry, e)
        } catch (e: GeneralSecurityException) {
            Diagnostics.failed("解开本机加密的数据", e)
            null
        } catch (e: ProviderException) {
            Diagnostics.failed("解开本机加密的数据", e)
            null
        }
    }

    /** 存没存这一项，只看有没有、不解密 */
    fun contains(entry: String): Boolean = preferences.contains(entry)

    fun put(entry: String, value: String) {
        preferences.edit().putString(entry, encrypt(value)).apply()
    }

    fun remove(entry: String) {
        preferences.edit().remove(entry).apply()
    }

    private fun forget(entry: String, cause: Exception): String? {
        Diagnostics.failed("解开本机加密的数据", cause)
        remove(entry)
        return null
    }

    private fun encrypt(text: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, key()) }
        return Base64.encodeToString(cipher.iv + cipher.doFinal(text.toByteArray()), Base64.NO_WRAP)
    }

    private fun decrypt(stored: String): String {
        val bytes = Base64.decode(stored, Base64.NO_WRAP)
        val spec = GCMParameterSpec(TAG_BITS, bytes, 0, IV_BYTES)
        val cipher = Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.DECRYPT_MODE, key(), spec) }
        return String(cipher.doFinal(bytes, IV_BYTES, bytes.size - IV_BYTES))
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance(KEY_STORE).apply { load(null) }
        return (store.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.secretKey ?: createKey()
    }

    private fun createKey(): SecretKey {
        val spec = KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEY_STORE).apply { init(spec) }.generateKey()
    }
}
