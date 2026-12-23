package com.coderzoe.seekx.core

/** 换头像，和网页设置页的头像上传一致：裁成 100×100 的 PNG 按表单上传，检查和提示照搬网页 */
internal object Avatars {
    /** 网页裁出来的头像边长 */
    const val SIZE = 100

    private const val MAX_SOURCE_KB = 10240
    private const val UPLOAD_PATH = "/api/avatar/upload"
    private const val TOO_SOON = 429
    private val UPLOADED = setOf(200, 201)

    private const val ONLY_IMAGE = "仅限图片格式"
    private const val TOO_LARGE = "单文件大小不能超过 "
    private const val TOO_SMALL = "图片最低像素为（宽*高）："
    private const val UPLOAD_FAILED = "图片上传失败"
    private const val UPLOAD_TOO_SOON = "上传时间最短间隔为一分钟"

    /** 传好后网页头像组件里的原话 */
    const val UPLOADED_TEXT = "上传成功"

    /** 选的文件能不能用：type 是文件的类型，bytes 是文件大小 */
    fun fileProblem(type: String?, bytes: Long): String? = when {
        type == null || "image" !in type -> ONLY_IMAGE
        bytes / 1024.0 > MAX_SOURCE_KB -> "$TOO_LARGE${MAX_SOURCE_KB}kb"
        else -> null
    }

    /** 原图够不够大，width、height 是原图的像素 */
    fun sizeProblem(width: Int, height: Int): String? = if (width < SIZE || height < SIZE) "$TOO_SMALL$SIZE*$SIZE" else null

    /** 网页的表单：两个固定字段，再是裁好的 PNG，字段名 img */
    fun request(png: ByteArray) = SiteRequest(
        path = UPLOAD_PATH,
        body = null,
        headers = mapOf(Requests.CHALLENGE_HEADER to Requests.CHALLENGE_TOKEN),
        form = SiteForm(listOf("token" to "123456798", "name" to "avatar"), SiteFile("img", "img.png", "image/png", png)),
    )

    /** 上传完按状态码判断，网页不看回复内容。没成功时抛出带网页原话的 [SiteRefusal] */
    fun uploaded(status: Int) {
        when (status) {
            in UPLOADED -> Unit
            TOO_SOON -> throw SiteRefusal(UPLOAD_TOO_SOON)
            else -> throw SiteRefusal(UPLOAD_FAILED)
        }
    }
}
