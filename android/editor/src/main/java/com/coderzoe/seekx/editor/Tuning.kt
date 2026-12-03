package com.coderzoe.seekx.editor

/* 编辑模块的可调参数 */

/** 一次最多选几张图片上传。图片一张张按顺序传，9 张以内等得不会太久，常见 app 也是一次最多 9 张 */
internal const val MAX_IMAGES = 9

/**
 * 停止输入多久后把草稿存进手机。连着打字时不每个字都写一次存储；关掉编辑框时会立刻再存一次，
 * 0.5 秒是 app 被系统直接杀掉时最多丢掉的那一点字
 */
internal const val DRAFT_SAVE_DELAY_MS = 500L
