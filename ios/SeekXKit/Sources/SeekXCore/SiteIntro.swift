/// 站点对自己的介绍和官方的联系方式，照网页页脚的"站内导航""其他平台""联系我们"（2026-12-03 核对）
public enum SiteIntro {
    /// 站点的图标：透明底上的黑色圆脸，两边各两道灰弧
    public static let iconUrl = "https://\(NodeSeek.host)/static/image/favicon/android-chrome-192x192.png"

    /// 官网的地址和给人看的写法
    public static let website = "https://\(NodeSeek.host)"
    public static let websiteName = "nodeseek.com"

    /// "关于本站"跳到的帖子：站长写的介绍
    public static let aboutPost = 68
    /// "隐私协议"跳到的帖子：隐私协议和服务条款，里面有用户行为规范
    public static let termsPost = 1
    /// "商家申请规则"那篇帖子
    public static let providerRulesPost = 6797

    /// 电报频道和群组的用户名，地址是 t.me/用户名
    public static let telegramChannel = "nodeseekc"
    public static let telegramGroup = "nodeseekg"

    /// "联系我们"里的电报和邮箱，都是站长 Lloyd 本人的
    public static let contactTelegram = "nodeseek"
    public static let contactEmail = "Lloyd@nodeseek.com"

    /// 用户名在网页上的地址，和在电报 app 里打开它的链接
    public static func telegramUrl(_ name: String) -> String { "https://t.me/\(name)" }
    public static func telegramAppUrl(_ name: String) -> String { "tg://resolve?domain=\(name)" }
}
