package com.coderzoe.seekx.core

private const val ESC = '\u001B'

/** 把带终端控制符的文字解析成带样式的文字段：文字颜色、背景色、加粗、斜体、下划线 */
internal object AnsiParser {
    private val STANDARD = intArrayOf(
        0x2E3436, 0xCC4B4B, 0x4E9A06, 0xC4A000, 0x4A86C8, 0xAD6FA8, 0x06989A, 0xD3D7CF,
        0x777A75, 0xEF6464, 0x8AE234, 0xFCE94F, 0x729FCF, 0xCF9FCA, 0x34E2E2, 0xEEEEEC,
    )

    /** 颜色编号和红绿蓝每一份的范围 */
    private val COLOR_RANGE = 0..255

    private data class Style(
        val rgb: Int? = null,
        val background: Int? = null,
        val bold: Boolean = false,
        val italic: Boolean = false,
        val underline: Boolean = false,
    )

    fun parse(text: String): List<CodeRun> {
        val runs = mutableListOf<CodeRun>()
        val current = StringBuilder()
        var style = Style()
        var index = 0

        fun flush() {
            if (current.isNotEmpty()) {
                runs += CodeRun(current.toString(), style.rgb, style.background, style.bold, style.italic, style.underline)
            }
            current.clear()
        }

        while (index < text.length) {
            val char = text[index]
            when {
                char == ESC -> {
                    val end = sequenceEnd(text, index)
                    if (text.getOrNull(index + 1) == '[' && text.getOrNull(end - 1) == 'm') {
                        flush()
                        style = applySgr(text.substring(index + 2, end - 1), style)
                    }
                    index = end
                }
                char == '\r' -> {
                    if (text.getOrNull(index + 1) != '\n') current.append('\n')
                    index++
                }
                else -> {
                    current.append(char)
                    index++
                }
            }
        }
        flush()
        return runs
    }

    private fun sequenceEnd(text: String, start: Int): Int {
        if (text.getOrNull(start + 1) != '[') return minOf(start + 2, text.length)
        var index = start + 2
        while (index < text.length && text[index] !in '@'..'~') index++
        return minOf(index + 1, text.length)
    }

    private fun applySgr(params: String, start: Style): Style {
        val codes = params.split(';').map { it.toIntOrNull() ?: 0 }
        var style = start
        var index = 0
        while (index < codes.size) {
            when (val code = codes[index]) {
                0 -> style = Style()
                1 -> style = style.copy(bold = true)
                3 -> style = style.copy(italic = true)
                4 -> style = style.copy(underline = true)
                22 -> style = style.copy(bold = false)
                23 -> style = style.copy(italic = false)
                24 -> style = style.copy(underline = false)
                39 -> style = style.copy(rgb = null)
                49 -> style = style.copy(background = null)
                in 30..37 -> style = style.copy(rgb = STANDARD[code - 30])
                in 90..97 -> style = style.copy(rgb = STANDARD[code - 90 + 8])
                in 40..47 -> style = style.copy(background = STANDARD[code - 40])
                in 100..107 -> style = style.copy(background = STANDARD[code - 100 + 8])
                38, 48 -> {
                    val (color, used) = extendedColor(codes, index + 1)
                    style = if (code == 38) style.copy(rgb = color) else style.copy(background = color)
                    index += used
                }
            }
            index++
        }
        return style
    }

    /** 读取 5;n 和 2;r;g;b 两种扩展颜色，返回颜色（编号不在 0 到 255 里的不是颜色，为 null）和用掉的参数个数 */
    private fun extendedColor(codes: List<Int>, start: Int): Pair<Int?, Int> = when (codes.getOrNull(start)) {
        5 -> codes.getOrNull(start + 1)?.takeIf { it in COLOR_RANGE }?.let(::palette256) to 2
        2 -> {
            val rgb = List(3) { codes.getOrNull(start + 1 + it) ?: 0 }
            rgb.takeIf { it.all(COLOR_RANGE::contains) }?.let { (r, g, b) -> (r shl 16) or (g shl 8) or b } to 4
        }
        else -> null to 0
    }

    private fun palette256(code: Int): Int = when (code) {
        in 0..15 -> STANDARD[code]
        in 16..231 -> {
            val value = code - 16
            val level = { step: Int -> if (step == 0) 0 else 55 + step * 40 }
            (level(value / 36) shl 16) or (level(value / 6 % 6) shl 8) or level(value % 6)
        }
        else -> {
            val gray = 8 + (code - 232) * 10
            (gray shl 16) or (gray shl 8) or gray
        }
    }
}
