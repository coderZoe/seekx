package com.coderzoe.seekx.core

private const val STICKER_PATH = "${NodeSeek.BASE_URL}/static/image/sticker"

/** 视频表情的静态图，网页的表情面板就用它 */
private const val STILL_EXTENSION = "png"

/** 视频表情的视频，网页正文里播放它 */
private const val VIDEO_EXTENSION = "webm"

/** 编辑器里的一个表情：code 是写进正文的短代码，站点把它显示成图片 */
data class EditorSticker(val code: String, val url: String)

data class StickerGroup(val name: String, val stickers: List<EditorSticker>)

/** 站点编辑器的表情，列表照抄网页编辑器脚本，短代码是组名加去掉扩展名的文件名；Fluent 一组是带透明背景的视频，表情面板里显示同名的静态 png */
internal object Stickers {
    private class Group(val key: String, val name: String, val files: List<String>, val video: Boolean = false)

    private val VIDEO_SOURCE = Regex("^(${Regex.escape(STICKER_PATH)}/[a-z]+/\\d+)\\.(webm|mov)$")

    private val GROUPS = listOf(
        Group("ac", "AC娘", numbered(1..54, 2, "png") + numbered(1001..1040, 4, "png") + numbered(2001..2055, 4, "png")),
        Group("yct", "洋葱头", numbered(1..22, 3, "gif")),
        Group(
            "xhj",
            "小黄鸡",
            listOf(
                "001.png", "002.png", "003.png", "004.gif", "005.png", "006.png", "007.png", "008.gif", "009.gif", "010.gif",
                "011.png", "012.gif", "013.gif", "014.gif", "015.gif", "016.gif", "017.gif", "018.gif", "019.gif", "020.gif",
                "021.gif", "022.png", "023.gif", "024.png", "025.png", "026.gif", "027.gif", "028.gif", "029.gif", "030.gif",
                "031.png", "032.png",
            ),
        ),
        Group("emoji", "Fluent", numbered(0..48, 2, null), video = true),
    )

    /** 短代码到所在的组和文件 */
    private val BY_NAME: Map<String, Pair<Group, String>> =
        GROUPS.flatMap { group -> group.files.map { file -> "${group.key}${file.substringBefore('.')}" to (group to file) } }.toMap()

    /** 表情插入正文的写法，两边留空格，和网页一致 */
    fun snippet(sticker: EditorSticker) = " ${sticker.code} "

    val pickable: List<StickerGroup> = GROUPS.map { group ->
        StickerGroup(group.name, group.files.map { EditorSticker(":${group.key}${it.substringBefore('.')}:", url(group, it)) })
    }

    /** 短代码 :name: 显示成什么，不是表情时为 null。:br: 是站点定义的换行 */
    fun inline(name: String): Inline? {
        if (name == LINE_BREAK) return Inline.LineBreak
        val (group, file) = BY_NAME[name] ?: return null
        if (!group.video) return Inline.Sticker(url(group, file), ":$name:")
        val base = "$STICKER_PATH/${group.key}/$file"
        return Inline.Sticker("$base.$VIDEO_EXTENSION", ":$name:", still = "$base.$STILL_EXTENSION")
    }

    /** 正文里的视频表情，sources 是它的视频地址，不是站点表情时为 null */
    fun video(sources: List<String>): Inline.Sticker? {
        val base = sources.firstNotNullOfOrNull { VIDEO_SOURCE.matchEntire(it)?.groupValues?.get(1) } ?: return null
        return Inline.Sticker("$base.$VIDEO_EXTENSION", codeOf(base), still = "$base.$STILL_EXTENSION")
    }

    /** 是不是站点表情的地址，图片和视频表情都算 */
    fun isStickerUrl(url: String): Boolean = url.startsWith("$STICKER_PATH/")

    /** 正文里的表情图片 */
    fun image(url: String) = Inline.Sticker(url, codeOf(url))

    /** 表情地址对应的短代码：地址是组名加文件名，短代码是组名加去掉扩展名的文件名；不是站点的表情时为 null */
    private fun codeOf(url: String): String? {
        val parts = url.removePrefix("$STICKER_PATH/").split('/')
        if (parts.size != 2) return null
        val name = parts[0] + parts[1].substringBefore('.')
        return ":$name:".takeIf { name in BY_NAME }
    }

    /** 视频表情的文件名没有扩展名，用它的静态图 */
    private fun url(group: Group, file: String): String {
        val name = if (group.video) "$file.$STILL_EXTENSION" else file
        return "$STICKER_PATH/${group.key}/$name"
    }

    private fun numbered(range: IntRange, digits: Int, extension: String?) =
        range.map { it.toString().padStart(digits, '0') + extension?.let { ext -> ".$ext" }.orEmpty() }

    private const val LINE_BREAK = "br"
}
