package com.coderzoe.seekx.feature.account

import androidx.annotation.RawRes

/** app 里用到的一份开源代码或图标：名字、许可证，notice 是项目自己写的版权声明（许可证原文里已经写了时为 null），text 是许可证原文 */
internal class OpenSource(val name: String, val license: String, val notice: String?, @param:RawRes val text: Int)

private const val APACHE = "Apache-2.0"
private const val MIT = "MIT"

/** 打包进 app 的开源库、改写进 app 的开源代码和用到的图标，按名字的字母顺序 */
internal val OPEN_SOURCE = listOf(
    OpenSource("Accompanist", APACHE, "Copyright 2020 The Android Open Source Project", R.raw.license_apache_2_0),
    OpenSource("AndroidSVG", APACHE, "Copyright 2013 Paul LeBeau, Cave Rock Software Ltd.", R.raw.license_apache_2_0),
    OpenSource("AndroidX", APACHE, "Copyright The Android Open Source Project", R.raw.license_apache_2_0),
    OpenSource("BoringSSL", APACHE, "Conscrypt 里带的加密库", R.raw.license_apache_2_0),
    OpenSource("Coil", APACHE, "Copyright 2026 Coil Contributors", R.raw.license_apache_2_0),
    OpenSource("commonmark-java", "BSD-2-Clause", null, R.raw.license_commonmark_java),
    OpenSource("Compose Multiplatform", APACHE, "Copyright 2023 The Android Open Source Project", R.raw.license_apache_2_0),
    OpenSource("Conscrypt", APACHE, "Copyright 2016 The Android Open Source Project", R.raw.license_apache_2_0),
    OpenSource("IconPark", APACHE, "Copyright 2019-present Bytedance Inc.", R.raw.license_apache_2_0),
    OpenSource("jsoup", MIT, null, R.raw.license_jsoup),
    OpenSource("Kotlin", APACHE, "Copyright 2010-2024 JetBrains s.r.o and respective authors and developers", R.raw.license_apache_2_0),
    OpenSource("kotlinx.coroutines", APACHE, "Copyright 2000-2020 JetBrains s.r.o. and Kotlin Programming Language contributors.", R.raw.license_apache_2_0),
    OpenSource("kotlinx.serialization", APACHE, "Copyright 2017-2020 JetBrains s.r.o.", R.raw.license_apache_2_0),
    OpenSource("linkify-it", MIT, null, R.raw.license_linkify_it),
    OpenSource("markdown-it", MIT, null, R.raw.license_markdown_it),
    OpenSource("Material Design Icons", APACHE, null, R.raw.license_apache_2_0),
    OpenSource("mdurl", MIT, null, R.raw.license_mdurl),
    OpenSource("Octicons", MIT, null, R.raw.license_octicons),
    OpenSource("OkHttp", APACHE, "Copyright 2019 Square, Inc.", R.raw.license_apache_2_0),
    OpenSource("Okio", APACHE, "Copyright 2013 Square, Inc.", R.raw.license_apache_2_0),
    OpenSource("Public Suffix List", "MPL-2.0", "OkHttp 里带的公共后缀表，原文在 https://publicsuffix.org/list/public_suffix_list.dat", R.raw.license_mpl_2_0),
    OpenSource("ZXing", APACHE, "Copyright 2007 ZXing authors", R.raw.license_apache_2_0),
)
