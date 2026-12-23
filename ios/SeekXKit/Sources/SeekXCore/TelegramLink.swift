/// 网页设置页"联系方式"里的 Telegram：绑定以后有未读消息时站点的 Telegram 机器人会提醒；地址、提示和取授权的做法都照网页
enum TelegramLink {
    static let botIdUrl = siteApi("/api/telegram/botid")
    static let accountUrl = siteApi("/api/account/telegram")
    private static let bindPath = "/api/account/bind-telegram"
    private static let unbindPath = "/api/account/unbind-telegram"
    /// 网页绑定时加载的 Telegram 登录组件
    private static let widgetUrl = "https://telegram.org/js/telegram-widget.js?21"
    /// 网页要的权限：让机器人能给用户发消息
    private static let requestAccess = "write"

    static let bindFailed = "绑定失败"
    static let bound = "绑定成功"
    static let unbound = "解绑成功"
    private static let unbindFailed = "解绑失败"
    private static let accountFailed = "获取绑定的telegram信息失败"

    /// 设置页内嵌的登录信息里绑没绑 Telegram，和网页一样看 telegram_id 有没有值
    static func isBound(_ config: JSONObject) -> Bool { config.object("user")?.truthy("telegram_id") ?? false }

    /// 机器人的编号，原样交给登录组件
    static func botId(_ text: String) throws -> String {
        guard let id = try Responses.accepted(text, refused: bindFailed).text("botId"), !id.isBlank else { throw SiteRefusal(bindFailed) }
        return id
    }

    /// 绑定的 Telegram 账号的名字：名和姓连起来，没有姓时只有名
    static func name(_ text: String) throws -> String {
        guard let detail = try Responses.accepted(text, refused: accountFailed).object("telegramDetail") else { throw UnreadableReply() }
        return [detail.string("first_name"), detail.string("last_name")].compactMap { $0 }.joined(separator: " ").trimmed
    }

    /// 登录组件给的授权数据原样交给站点，authData 是组件回调里那个对象的 JSON
    static func bindRequest(_ authData: String) -> SiteRequest { SiteRequest(path: bindPath, body: authData) }

    static func checkBound(_ text: String) throws {
        try Responses.accepted(text, refused: bindFailed)
    }

    static func unbindRequest() -> SiteRequest { SiteRequest(path: unbindPath, body: nil) }

    static func checkUnbound(_ text: String) throws {
        try Responses.accepted(text, refused: unbindFailed)
    }

    /// 在站点网页里跑：照网页加载 Telegram 登录组件，用机器人 botId 弹出 Telegram 的授权页，
    /// 拿到授权数据时调 bridge.done(授权数据的 JSON)，没拿到（用户没同意、关掉了、组件没加载出来）时调 bridge.failed()
    static func authScript(bridge: String, botId: String) -> String {
        """
        (() => {
            const fail = () => \(bridge).failed();
            const script = document.createElement('script');
            script.src = '\(widgetUrl)';
            script.onerror = fail;
            script.onload = () => {
                try {
                    Telegram.Login.auth({ bot_id: \(JSONWriter.string(botId)), request_access: '\(requestAccess)' }, (data) => data ? \(bridge).done(JSON.stringify(data)) : fail());
                } catch (e) {
                    fail();
                }
            };
            document.body.append(script);
        })();
        """
    }
}
