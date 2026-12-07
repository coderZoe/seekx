import Foundation

/* 数据层的可调参数 */

/// 原生请求等站点回应最多等多久：连接和每一段回应之间都算在里面。连接一般不到一秒，站点忙时页面会慢一些，20 秒还没动静多半是网断了或站点出了问题
nonisolated let siteRequestTimeout: TimeInterval = 20

/// 站点请求的名额每秒恢复几个，照登录后的限速定，大多数人都登录着。站点登录后每 0.33 秒恢复一个（每秒 3 个，
/// 没登录时每秒 10 个），这里每秒 2.5 个，留出半个给 app 管不到的请求：网页里站点脚本自己发的（登录页、过人机验证的页面）、
/// 同一账号在网页上开着的 NodeSeek X（每 5 秒查一次未读数）
nonisolated let paceRate = 2.5

/// 名额最多攒几个，也就是一下子最多发几个。站点登录后最多攒约 9 个，其中 5 个立即处理、另外 4 个排队慢慢放；
/// 攒 5 个时站点那边不用排队，排队的 4 个留给 app 管不到的请求
nonisolated let paceBurst = 5.0

/// 提前取的和定时查的用到还剩几个名额为止，剩下的留给用户点的。用户点一下最多要两个请求，
/// 比如回帖：发出去以后还要取新楼层所在的那一页，留 2 个，后台再忙也能马上发出去
nonisolated let paceReserve = 2.0

/// 被站点拒绝后速度最低降到每秒几个。一次请求约 0.4 秒，每秒半个时一屏的内容也就几秒取完
nonisolated let paceMinRate = 0.5

/// 被拒后多久没再被拒就加速一档。站点的名额 3 秒就恢复满，10 秒没再被拒说明站点那边已经宽松了
nonisolated let paceRecover: Duration = .seconds(10)

/// 每次加速加回每秒几个。从被拒时降到的一半（每秒 1.25 个）回到 2.5 个要 30 秒
nonisolated let paceRecoverStep = 0.5

/// 读取被限速拒绝后，等名额恢复再读，最多重读几次。之前已经减了速，两次还被拒多半是站点那边忙，告诉用户稍后再试
nonisolated let readRetries = 2

/// 人机验证等多久还没通过才亮出验证卡片让用户点。多数时候一秒内自动通过（登录页实测），等一会儿免得卡片闪一下就没了；
/// 要令牌的验证页提前就在跑，用的时候多半已经通过，不用等
let verificationQuiet: Duration = .milliseconds(1200)

/// 被 Cloudflare 拦下时，过验证的隐藏网页最多等多久第一次加载完。验证页要跑 Cloudflare 的脚本，网络慢时更久，给得宽一些
let challengePageLoadTimeout: Duration = .seconds(45)

/// 短信动态验证时隔多久问一次站点收到短信没有，照网页的 5 秒。用户发出短信后什么时候到站点不知道，站点收到时也不会告诉 app，
/// 只能去问；一次问一个请求，5 秒一次只占名额的 8%（每秒 0.2 个 ÷ 2.5 个）
let smsCheckInterval: Duration = .seconds(5)

/// 短信动态验证最多问几次，照网页的 12 次：连同间隔一共 1 分钟，短信一般几秒到几十秒送到，1 分钟还没到多半是号码或内容不对
let smsCheckTimes = 12
