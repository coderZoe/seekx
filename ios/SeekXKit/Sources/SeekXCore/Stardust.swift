/// 星辰转账，和网页一致：先向站点确认收款人，用户确认后再转出，两个接口都带请求签名；给一个人转账照个人主页的转账框，按收款码付款照付款页
enum Stardust {
    private static let preparePath = "/api/stardust/payment-prepare"
    private static let sendPath = "/api/stardust/send"
    /// 网页转账表单里 Ref ID 的默认值
    private static let refId = 100

    static func prepareRequest(_ uid: Int) -> SiteRequest {
        SiteRequest(path: preparePath, body: Requests.json(["receiver_id": uid, "origin": NodeSeek.baseUrl]), signed: true)
    }

    /// 确认收款人的回复里收款人的名字。站点拒绝或没给名字时抛出 `SiteRefusal`，说法照网页的转账框，不用站点的原话
    static func receiver(_ text: String) throws -> String {
        guard let json = JSONObject(text: text), json.bool("success") == true, let name = json.string("receiver_name")?.nonEmpty else {
            throw SiteRefusal("获取转账基本信息失败")
        }
        return name
    }

    /// 数额和网页一样以文字发出：网页的数额来自输入框
    static func sendRequest(_ uid: Int, amount: Int) -> SiteRequest {
        SiteRequest(path: sendPath, body: Requests.json(["member_id": uid, "diff": String(amount), "ref_id": refId]), signed: true)
    }

    /// 转出的回复，站点不接受时抛出 `SiteRefusal`，没给原因时照网页的转账框写"发送失败"
    static func checkSent(_ text: String) throws {
        try Responses.accepted(text, refused: "发送失败")
    }

    /// 付款页确认收款人的回复里收款人的名字，站点没给时为 nil。说法照付款页：站点没给原因时"获取支付基础信息失败"，站点不认这个来源时"调用支付的网站未被授权"
    static func paymentReceiver(_ text: String) throws -> String? {
        let json = try Responses.accepted(text, refused: "获取支付基础信息失败")
        guard json.bool("allowedOrigin") == true else { throw SiteRefusal("调用支付的网站未被授权") }
        return json.string("receiver_name")
    }

    /// 按收款码付款，内容和付款页一样：数额、编号是数字，带上是不是一次性
    static func payRequest(_ code: ReceiveCode) -> SiteRequest {
        SiteRequest(
            path: sendPath,
            body: Requests.json(["member_id": code.memberId, "diff": code.amount, "ref_id": code.refId, "onetime": code.onetime]),
            signed: true
        )
    }

    /// 付款的回复，站点不接受时抛出 `SiteRefusal`，没给原因时照付款页写"转账失败"
    static func checkPaid(_ text: String) throws {
        try Responses.accepted(text, refused: "转账失败")
    }
}
