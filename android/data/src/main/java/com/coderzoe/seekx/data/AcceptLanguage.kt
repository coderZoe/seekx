package com.coderzoe.seekx.data

import android.os.LocaleList
import java.util.Locale

/** 手机上的语言代码里，WebView 换成新写法的那几个 */
private val RENAMED_LANGUAGES = mapOf("iw" to "he", "ji" to "yi", "in" to "id", "tl" to "fil")

/** 手机现在的语言列表，写成 WebView 发的 Accept-Language */
internal fun deviceAcceptLanguage(): String {
    val locales = LocaleList.getDefault()
    return acceptLanguage(List(locales.size()) { locales[it] })
}

/**
 * 语言列表写成 WebView 发的 Accept-Language：每种语言写成"语言-地区"，带地区的后面补上只有语言的那一项（下一种是同一语言时不补），
 * 重复的去掉；第一项不写权重，之后依次 q=0.9、0.8……到 0.1 为止
 */
internal fun acceptLanguage(locales: List<Locale>): String {
    val tags = locales.map { locale ->
        val language = RENAMED_LANGUAGES[locale.language] ?: locale.language
        if (locale.country.isEmpty()) language else "$language-${locale.country}"
    }
    val expanded = buildList {
        tags.forEachIndexed { index, tag ->
            add(tag)
            val language = tag.substringBefore('-')
            if (language != tag && tags.getOrNull(index + 1)?.substringBefore('-') != language) add(language)
        }
    }.distinct()
    return expanded.mapIndexed { index, tag -> if (index == 0) tag else "$tag;q=0.${maxOf(10 - index, 1)}" }.joinToString(",")
}
