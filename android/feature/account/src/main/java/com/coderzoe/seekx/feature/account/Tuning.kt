package com.coderzoe.seekx.feature.account

/**
 * 问手机上的 Google Play 有没有新版本，最多等多久。Play 连得上 Google 时一秒内就回答；连不上时既不报错也不回答，不设上限会一直等。
 * 给 30 秒，网络慢时也够 Play 答完
 */
internal const val PLAY_ANSWER_TIMEOUT_MS = 30_000L
