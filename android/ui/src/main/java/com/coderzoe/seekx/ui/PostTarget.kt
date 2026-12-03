package com.coderzoe.seekx.ui

/** 要打开的帖子：floor 是打开后跳到的楼层，title、commentCount 是打开前已经知道的标题和评论数 */
data class PostTarget(val postId: Long, val title: String? = null, val floor: Int? = null, val commentCount: Int? = null)
