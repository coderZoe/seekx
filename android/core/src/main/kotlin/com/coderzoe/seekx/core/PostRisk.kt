package com.coderzoe.seekx.core

/** 帖子里的交易风险提醒，照站点自己的脚本：交易和拼车帖按楼主的 uid 查一次等级，不超过 1 级时提醒 */
internal object PostRisk {
    private val CHECKED_CATEGORIES = setOf("trade", "carpool")
    private const val RISKY_OP_LEVEL = 1
    private const val ALERT = "『温馨提醒』检测到楼主用户等级在lv1以下，交易需要通过中介，禁止发起拼车"

    fun checks(category: String?): Boolean = category in CHECKED_CATEGORIES

    fun alert(category: String?, opLevel: Int): String? = ALERT.takeIf { checks(category) && opLevel <= RISKY_OP_LEVEL }
}
