package com.coderzoe.seekx.data

import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.drawable.AnimationDrawable
import android.graphics.drawable.BitmapDrawable
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import coil3.DrawableImage
import coil3.ImageLoader
import coil3.asImage
import coil3.decode.DecodeResult
import coil3.decode.Decoder
import coil3.fetch.SourceFetchResult
import coil3.request.Options
import okio.ByteString.Companion.toByteString

private val WEBM_MAGIC = byteArrayOf(0x1A, 0x45, 0xDF.toByte(), 0xA3.toByte()).toByteString()

/** 把带透明背景的 VP9 视频解成循环播放的动图：颜色和透明层两段数据用系统的 VP9 解码器分别解出来，透明层的亮度就是透明度 */
internal class AlphaVideoDecoder(private val result: SourceFetchResult, private val resources: Resources) : Decoder {
    override suspend fun decode(): DecodeResult {
        val video = WebmReader.read(result.source.source().readByteArray())
        val colors = decodeStream(video, video.frames.map { it.color }, chroma = true)
        val alphas = if (video.frames.all { it.alpha != null }) decodeStream(video, video.frames.map { it.alpha!! }, chroma = false) else null
        val animation = FrameAnimation()
        video.frames.forEachIndexed { index, frame ->
            val color = colors[frame.timeMs] ?: return@forEachIndexed
            val bitmap = compose(color, alphas?.get(frame.timeMs), video.width, video.height)
            val next = video.frames.getOrNull(index + 1)?.timeMs
            animation.add(BitmapDrawable(resources, bitmap), next?.let { (it - frame.timeMs).toInt() } ?: VIDEO_LAST_FRAME_MS)
        }
        if (animation.numberOfFrames == 0) throw IllegalStateException("视频表情解码失败")
        return DecodeResult(animation.asImage(), isSampled = false)
    }

    class Factory : Decoder.Factory {
        override fun create(result: SourceFetchResult, options: Options, imageLoader: ImageLoader): Decoder? {
            if (!result.source.source().rangeEquals(0, WEBM_MAGIC)) return null
            return AlphaVideoDecoder(result, options.context.resources)
        }
    }

    /** 按帧的毫秒时间取解码后的画面 */
    private fun decodeStream(video: WebmVideo, frames: List<ByteArray>, chroma: Boolean): Map<Long, Planes> {
        val codec = MediaCodec.createDecoderByType(MediaFormat.MIMETYPE_VIDEO_VP9)
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_VP9, video.width, video.height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
        }
        val output = mutableMapOf<Long, Planes>()
        try {
            codec.configure(format, null, null, 0)
            codec.start()
            val info = MediaCodec.BufferInfo()
            val deadline = System.currentTimeMillis() + VIDEO_DECODE_DEADLINE_MS
            var next = 0
            var inputDone = false
            while (System.currentTimeMillis() < deadline) {
                if (!inputDone) {
                    val index = codec.dequeueInputBuffer(VIDEO_DEQUEUE_TIMEOUT_US)
                    if (index >= 0) {
                        if (next < frames.size) {
                            val data = frames[next]
                            codec.getInputBuffer(index)!!.put(data)
                            codec.queueInputBuffer(index, 0, data.size, video.frames[next].timeMs * 1000, 0)
                            next++
                        } else {
                            codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        }
                    }
                }
                val index = codec.dequeueOutputBuffer(info, VIDEO_DEQUEUE_TIMEOUT_US)
                if (index >= 0) {
                    if (info.size > 0) codec.getOutputImage(index)?.use { output[info.presentationTimeUs / 1000] = Planes.of(it, chroma) }
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
        } finally {
            codec.stop()
            codec.release()
        }
        return output
    }

    /** 颜色按 BT.601 有限范围从 YUV 转成 RGB，透明层的亮度直接作为透明度 */
    private fun compose(color: Planes, alpha: Planes?, width: Int, height: Int): Bitmap {
        val pixels = IntArray(width * height)
        val chromaWidth = (width + 1) / 2
        for (row in 0 until height) {
            for (column in 0 until width) {
                val at = row * width + column
                val chromaAt = (row / 2) * chromaWidth + column / 2
                val y = (color.y[at].toInt() and 0xFF) - 16
                val u = (color.u[chromaAt].toInt() and 0xFF) - 128
                val v = (color.v[chromaAt].toInt() and 0xFF) - 128
                val red = clamp((298 * y + 409 * v + 128) shr 8)
                val green = clamp((298 * y - 100 * u - 208 * v + 128) shr 8)
                val blue = clamp((298 * y + 516 * u + 128) shr 8)
                val opacity = alpha?.y?.get(at)?.toInt()?.and(0xFF) ?: 0xFF
                pixels[at] = (opacity shl 24) or (red shl 16) or (green shl 8) or blue
            }
        }
        return Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888)
    }

    private fun clamp(value: Int) = value.coerceIn(0, 255)

    /** 解码后的一帧，三个平面都去掉了行尾的填充。透明层只要亮度 */
    private class Planes(val y: ByteArray, val u: ByteArray, val v: ByteArray) {
        companion object {
            fun of(image: Image, chroma: Boolean): Planes {
                val width = image.width
                val height = image.height
                val y = copy(image.planes[0], width, height)
                if (!chroma) return Planes(y, ByteArray(0), ByteArray(0))
                val chromaWidth = (width + 1) / 2
                val chromaHeight = (height + 1) / 2
                return Planes(y, copy(image.planes[1], chromaWidth, chromaHeight), copy(image.planes[2], chromaWidth, chromaHeight))
            }

            private fun copy(plane: Image.Plane, width: Int, height: Int): ByteArray {
                val buffer = plane.buffer
                val out = ByteArray(width * height)
                for (row in 0 until height) {
                    for (column in 0 until width) {
                        out[row * width + column] = buffer.get(row * plane.rowStride + column * plane.pixelStride)
                    }
                }
                return out
            }
        }
    }
}

/** 循环播放的帧动画，告诉图片缓存所有帧一共占多少内存，缓存才不会按一帧的大小低估 */
private class FrameAnimation : AnimationDrawable(), DrawableImage.SizeProvider {
    private var bytes = 0L

    init {
        isOneShot = false
    }

    fun add(frame: BitmapDrawable, durationMs: Int) {
        addFrame(frame, durationMs)
        bytes += frame.bitmap.allocationByteCount
    }

    override val size: Long get() = bytes
}
