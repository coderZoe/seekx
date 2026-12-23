/// 站点给的身份称号；kind 是网页上专门配了颜色的那几种身份之一，别的为 nil
public struct Role: Hashable, Sendable {
    public let text: String
    public let kind: RoleKind?
}

/// 网页样式表里专门配了颜色的身份，rawValue 是站点数据里的身份名
public enum RoleKind: String, Hashable, Sendable, CaseIterable {
    case owner = "creater"
    case admin
    case developer = "dev"
    case provider
    case aiService = "ai-service"
    case ispService = "isp-service"
    case agency
    case partner
    case channelOwner = "channel-owner"
    case blogOwner = "blog-owner"
    case arrange
    case recycler
    case fraud
    case banned
    case suspend
}

/// 站点数据里的身份列表，没有显示文字的不要
func parseRoles(_ items: [JSONObject]) -> [Role] {
    items.compactMap { item in
        guard let text = item.string("display_text"), !text.isBlank else { return nil }
        return Role(text: text, kind: item.string("name").flatMap(RoleKind.init(rawValue:)))
    }
}
