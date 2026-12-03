package com.coderzoe.seekx.data

import java.io.ByteArrayOutputStream
import java.io.DataOutputStream
import java.io.IOException
import java.nio.BufferUnderflowException
import java.nio.ByteBuffer

/** 一条 HTTPS 记录里的 ECH 配置（ECHConfigList），和记录的有效期（秒） */
internal class EchRecord(val keys: ByteArray, val ttlSeconds: Long)

/** 加密 DNS（RFC 8484）的报文：只拼查一个域名 HTTPS 记录的问题，只读回答里 HTTPS 记录的 ech 参数 */
internal object DnsMessages {
    const val TYPE = "application/dns-message"

    private const val TYPE_HTTPS = 65
    private const val CLASS_IN = 1
    private const val RECURSION_DESIRED = 0x0100
    private const val RCODE_MASK = 0x000F
    private const val POINTER = 0xC0
    private const val ECH_PARAM = 5

    fun httpsQuery(host: String): ByteArray {
        val bytes = ByteArrayOutputStream()
        DataOutputStream(bytes).run {
            writeShort(0)
            writeShort(RECURSION_DESIRED)
            writeShort(1)
            writeShort(0)
            writeShort(0)
            writeShort(0)
            host.split('.').forEach { label ->
                writeByte(label.length)
                writeBytes(label)
            }
            writeByte(0)
            writeShort(TYPE_HTTPS)
            writeShort(CLASS_IN)
        }
        return bytes.toByteArray()
    }

    /** 回答里第一条带 ech 参数的 HTTPS 记录，DNS 报错或者没有这样的记录时为 null；报文读不通时抛出 IOException */
    fun echRecord(message: ByteArray): EchRecord? = try {
        read(ByteBuffer.wrap(message))
    } catch (e: BufferUnderflowException) {
        throw IOException("DNS 回答不完整", e)
    } catch (e: IllegalArgumentException) {
        throw IOException("DNS 回答不完整", e)
    }

    private fun read(buffer: ByteBuffer): EchRecord? {
        buffer.short
        if (buffer.unsigned() and RCODE_MASK != 0) return null
        val questions = buffer.unsigned()
        val answers = buffer.unsigned()
        buffer.position(buffer.position() + 4)
        repeat(questions) {
            skipName(buffer)
            buffer.position(buffer.position() + 4)
        }
        repeat(answers) {
            skipName(buffer)
            val type = buffer.unsigned()
            buffer.short
            val ttl = buffer.int.toLong() and 0xFFFFFFFFL
            val data = ByteArray(buffer.unsigned()).also(buffer::get)
            if (type == TYPE_HTTPS) echParam(ByteBuffer.wrap(data))?.let { return EchRecord(it, ttl) }
        }
        return null
    }

    /** HTTPS 记录的内容：优先级、目标名（不压缩）、一串参数（键、长度、值） */
    private fun echParam(data: ByteBuffer): ByteArray? {
        data.short
        skipName(data)
        while (data.hasRemaining()) {
            val key = data.unsigned()
            val value = ByteArray(data.unsigned()).also(data::get)
            if (key == ECH_PARAM) return value
        }
        return null
    }

    /** 跳过一个域名：一节节的标签以 0 结尾，或者在某处换成指向前面的指针 */
    private fun skipName(buffer: ByteBuffer) {
        while (true) {
            val length = buffer.get().toInt() and 0xFF
            when {
                length == 0 -> return
                length and POINTER == POINTER -> {
                    buffer.get()
                    return
                }
                else -> buffer.position(buffer.position() + length)
            }
        }
    }

    private fun ByteBuffer.unsigned(): Int = short.toInt() and 0xFFFF
}
