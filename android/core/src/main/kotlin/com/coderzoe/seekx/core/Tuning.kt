package com.coderzoe.seekx.core

/* core 的可调参数 */

/** 通知里摘一层楼的内容时最多取多少字。通知行最多显示两三行，120 字足够填满，再多也显示不出来 */
internal const val SNIPPET_MAX_LENGTH = 120

/**
 * 正文里的元素最多套几层（引用套引用、列表套列表这些），再往里只留文字。列表每层是两个元素、缩进 35，套到 10 层手机上已经没有地方显示字；
 * 解析和显示都是一层层往里走，不设上限时别人发一段套几千层的内容就能让栈放不下
 */
internal const val MAX_NESTING = 20
