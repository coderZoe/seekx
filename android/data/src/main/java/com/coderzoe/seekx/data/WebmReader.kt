package com.coderzoe.seekx.data

/** 一帧：颜色和透明层各是一段 VP9 数据，time 是毫秒 */
internal class WebmFrame(val timeMs: Long, val color: ByteArray, val alpha: ByteArray?)

internal class WebmVideo(val width: Int, val height: Int, val frames: List<WebmFrame>)

/** 读 WebM 文件里的视频帧，连同每帧附加数据（BlockAdditional）里的透明层；只读表情用到的部分：一条视频轨，没有分段打包 */
internal object WebmReader {
    private const val SEGMENT = 0x18538067L
    private const val INFO = 0x1549A966L
    private const val TIMECODE_SCALE = 0x2AD7B1L
    private const val TRACKS = 0x1654AE6BL
    private const val TRACK_ENTRY = 0xAEL
    private const val VIDEO = 0xE0L
    private const val PIXEL_WIDTH = 0xB0L
    private const val PIXEL_HEIGHT = 0xBAL
    private const val CLUSTER = 0x1F43B675L
    private const val CLUSTER_TIME = 0xE7L
    private const val SIMPLE_BLOCK = 0xA3L
    private const val BLOCK_GROUP = 0xA0L
    private const val BLOCK = 0xA1L
    private const val BLOCK_ADDITIONS = 0x75A1L
    private const val BLOCK_MORE = 0xA6L
    private const val BLOCK_ADDITIONAL = 0xA5L
    private const val DEFAULT_TIMECODE_SCALE = 1_000_000L
    private const val LACING_MASK = 0x06

    private val CONTAINERS = setOf(SEGMENT, INFO, TRACKS, TRACK_ENTRY, VIDEO, CLUSTER, BLOCK_GROUP, BLOCK_ADDITIONS, BLOCK_MORE)

    fun read(bytes: ByteArray): WebmVideo {
        val state = State()
        walk(bytes, 0, bytes.size, state)
        if (state.width <= 0 || state.height <= 0 || state.frames.isEmpty()) throw IllegalArgumentException("不是视频表情")
        val scale = state.timecodeScale
        return WebmVideo(state.width, state.height, state.frames.map { WebmFrame(it.time * scale / DEFAULT_TIMECODE_SCALE, it.color, it.alpha) })
    }

    private class RawFrame(val time: Long, val color: ByteArray, var alpha: ByteArray? = null)

    private class State {
        var timecodeScale = DEFAULT_TIMECODE_SCALE
        var width = 0
        var height = 0
        var clusterTime = 0L
        val frames = mutableListOf<RawFrame>()
    }

    private fun walk(bytes: ByteArray, start: Int, end: Int, state: State) {
        var position = start
        while (position < end) {
            val id = readId(bytes, position) ?: return
            val size = readSize(bytes, position + id.length) ?: return
            val dataStart = position + id.length + size.length
            val dataEnd = if (size.value < 0) end else minOf(end.toLong(), dataStart + size.value).toInt()
            when (id.value) {
                in CONTAINERS -> walk(bytes, dataStart, dataEnd, state)
                TIMECODE_SCALE -> state.timecodeScale = readUnsigned(bytes, dataStart, dataEnd)
                PIXEL_WIDTH -> state.width = readUnsigned(bytes, dataStart, dataEnd).toInt()
                PIXEL_HEIGHT -> state.height = readUnsigned(bytes, dataStart, dataEnd).toInt()
                CLUSTER_TIME -> state.clusterTime = readUnsigned(bytes, dataStart, dataEnd)
                SIMPLE_BLOCK, BLOCK -> readBlock(bytes, dataStart, dataEnd, state)?.let(state.frames::add)
                BLOCK_ADDITIONAL -> state.frames.lastOrNull()?.alpha = bytes.copyOfRange(dataStart, dataEnd)
            }
            position = dataEnd
        }
    }

    /** 一个视频块：轨道号、相对时间、标志位，后面是这一帧的数据 */
    private fun readBlock(bytes: ByteArray, start: Int, end: Int, state: State): RawFrame? {
        val track = readSize(bytes, start) ?: return null
        val header = start + track.length
        if (header + 3 > end) return null
        val relative = ((bytes[header].toInt() shl 8) or (bytes[header + 1].toInt() and 0xFF)).toShort().toLong()
        val flags = bytes[header + 2].toInt()
        if (flags and LACING_MASK != 0) return null
        return RawFrame(state.clusterTime + relative, bytes.copyOfRange(header + 3, end))
    }

    private class Number(val value: Long, val length: Int)

    /** 元素编号：保留长度标记位 */
    private fun readId(bytes: ByteArray, position: Int): Number? {
        val length = lengthOf(bytes, position) ?: return null
        if (length > 4 || position + length > bytes.size) return null
        var value = 0L
        for (index in 0 until length) value = (value shl 8) or (bytes[position + index].toLong() and 0xFF)
        return Number(value, length)
    }

    /** 元素长度：去掉长度标记位，全部是 1 表示长度未知，记为 -1 */
    private fun readSize(bytes: ByteArray, position: Int): Number? {
        val length = lengthOf(bytes, position) ?: return null
        if (position + length > bytes.size) return null
        var value = (bytes[position].toLong() and 0xFF) and (0xFFL shr length)
        var allOnes = value == (0xFFL shr length)
        for (index in 1 until length) {
            val byte = bytes[position + index].toLong() and 0xFF
            allOnes = allOnes && byte == 0xFFL
            value = (value shl 8) or byte
        }
        return Number(if (allOnes) -1 else value, length)
    }

    private fun lengthOf(bytes: ByteArray, position: Int): Int? {
        if (position >= bytes.size) return null
        val first = bytes[position].toInt() and 0xFF
        if (first == 0) return null
        return Integer.numberOfLeadingZeros(first) - 23
    }

    private fun readUnsigned(bytes: ByteArray, start: Int, end: Int): Long {
        var value = 0L
        for (index in start until end) value = (value shl 8) or (bytes[index].toLong() and 0xFF)
        return value
    }
}
