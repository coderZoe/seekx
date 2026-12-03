package com.coderzoe.seekx.data

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.exifinterface.media.ExifInterface
import java.io.ByteArrayInputStream
import java.io.IOException
import java.nio.ByteBuffer

/** 解出来的图：bitmap 已经摆正，sample 是解的时候缩小了几倍 */
internal class DecodedPhoto(val bitmap: Bitmap, val sample: Int)

/** 解出手机里的一张图，按拍照时记的方向摆正；maxSide 不为 null 时按 2 的倍数缩小到最长边不超过它，认不出的格式为 null */
internal fun decodePhoto(bytes: ByteArray, maxSide: Int? = null): DecodedPhoto? =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) decodeWithImageDecoder(bytes, maxSide) else decodeWithBitmapFactory(bytes, maxSide)

@RequiresApi(Build.VERSION_CODES.P)
private fun decodeWithImageDecoder(bytes: ByteArray, maxSide: Int?): DecodedPhoto? {
    var sample = 1
    val bitmap = try {
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, info, _ ->
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            if (maxSide != null) {
                sample = sampleFor(info.size.width, info.size.height, maxSide)
                decoder.setTargetSampleSize(sample)
            }
        }
    } catch (e: IOException) {
        return null
    }
    return DecodedPhoto(bitmap, sample)
}

private fun decodeWithBitmapFactory(bytes: ByteArray, maxSide: Int?): DecodedPhoto? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
    val sample = if (maxSide != null && bounds.outWidth > 0) sampleFor(bounds.outWidth, bounds.outHeight, maxSide) else 1
    val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
    val turn = orientation(bytes) ?: return DecodedPhoto(decoded, sample)
    val upright = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, turn, true)
    if (upright !== decoded) decoded.recycle()
    return DecodedPhoto(upright, sample)
}

/** 图里记的拍照方向换成摆正要做的变换，本来就是正的时为 null */
private fun orientation(bytes: ByteArray): Matrix? {
    val value = try {
        ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
    } catch (e: IOException) {
        return null
    }
    return when (value) {
        ExifInterface.ORIENTATION_ROTATE_90 -> Matrix().apply { postRotate(90f) }
        ExifInterface.ORIENTATION_ROTATE_180 -> Matrix().apply { postRotate(180f) }
        ExifInterface.ORIENTATION_ROTATE_270 -> Matrix().apply { postRotate(270f) }
        ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> Matrix().apply { postScale(-1f, 1f) }
        ExifInterface.ORIENTATION_FLIP_VERTICAL -> Matrix().apply { postScale(1f, -1f) }
        ExifInterface.ORIENTATION_TRANSPOSE -> Matrix().apply { postRotate(90f); postScale(-1f, 1f) }
        ExifInterface.ORIENTATION_TRANSVERSE -> Matrix().apply { postRotate(270f); postScale(-1f, 1f) }
        else -> null
    }
}

/** 缩小几倍（2 的倍数）最长边才不超过 maxSide */
private fun sampleFor(width: Int, height: Int, maxSide: Int): Int {
    var sample = 1
    while (maxOf(width, height) / sample > maxSide) sample *= 2
    return sample
}
