package com.coderzoe.seekx.core

import kotlinx.serialization.json.put

/** 星辰转账，和网页一致：先向站点确认收款人，用户确认后再转出，两个接口都带请求签名；给一个人转账照个人主页的转账框，按收款码付款照付款页 */
internal object Stardust {
    private const val PREPARE_PATH = "/api/stardust/payment-prepare"
    private const val SEND_PATH = "/api/stardust/send"

    /** 网页转账表单里 Ref ID 的默认值 */
    private const val REF_ID = 100

    fun prepareRequest(uid: Long) = SiteRequest(
        path = PREPARE_PATH,
        body = Requests.json {
            put("receiver_id", uid)
            put("origin", NodeSeek.BASE_URL)
        },
        signed = true,
    )

    /** 确认收款人的回复里收款人的名字。站点拒绝或没给名字时抛出 [SiteRefusal]，说法照网页的转账框，不用站点的原话 */
    fun receiver(text: String): String {
        val json = parseJsonObject(text)?.takeIf { it.bool("success") == true }
        return json?.str("receiver_name")?.takeIf { it.isNotEmpty() } ?: throw SiteRefusal("获取转账基本信息失败")
    }

    /** 数额和网页一样以文字发出：网页的数额来自输入框 */
    fun sendRequest(uid: Long, amount: Int) = SiteRequest(
        path = SEND_PATH,
        body = Requests.json {
            put("member_id", uid)
            put("diff", amount.toString())
            put("ref_id", REF_ID)
        },
        signed = true,
    )

    /** 转出的回复，站点不接受时抛出 [SiteRefusal]，没给原因时照网页的转账框写"发送失败" */
    fun checkSent(text: String) {
        Responses.accepted(text, refused = "发送失败")
    }

    /** 付款页确认收款人的回复里收款人的名字，站点没给时为 null。说法照付款页：站点没给原因时"获取支付基础信息失败"，站点不认这个来源时"调用支付的网站未被授权" */
    fun paymentReceiver(text: String): String? {
        val json = Responses.accepted(text, refused = "获取支付基础信息失败")
        if (json.bool("allowedOrigin") != true) throw SiteRefusal("调用支付的网站未被授权")
        return json.str("receiver_name")
    }

    /** 按收款码付款，内容和付款页一样：数额、编号是数字，带上是不是一次性 */
    fun payRequest(code: ReceiveCode) = SiteRequest(
        path = SEND_PATH,
        body = Requests.json {
            put("member_id", code.memberId)
            put("diff", code.amount)
            put("ref_id", code.refId)
            put("onetime", code.onetime)
        },
        signed = true,
    )

    /** 付款的回复，站点不接受时抛出 [SiteRefusal]，没给原因时照付款页写"转账失败" */
    fun checkPaid(text: String) {
        Responses.accepted(text, refused = "转账失败")
    }
}
