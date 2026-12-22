import Foundation

/// 站点规则的入口，按业务分组转给管这块业务的对象。站点的访问细节（地址、请求、响应的解析和页面脚本）只给数据层用，
/// 标了 `@_spi(SiteAccess)`：数据层用 `@_spi(SiteAccess) import SeekXCore` 才看得到，界面模块看不到
public enum NodeSeek {
    /// 站点的域名
    @_spi(SiteAccess) public static let host = "www.nodeseek.com"
    @_spi(SiteAccess) public static let baseUrl = "https://\(host)"

    /// 按页码取的列表的第一页
    public static let firstPage = 1

    /// 网页的设置页，页面里带着分区和登录信息
    @_spi(SiteAccess) public static let settingPage = siteSettingPage

    // MARK: 登录

    @_spi(SiteAccess) public static let loginUrl = SignIn.loginUrl
    @_spi(SiteAccess) public static let registerUrl = SignIn.registerUrl

    /// 页面脚本：读取登录信息，结果交给 [parseAccount]
    @_spi(SiteAccess) public static let accountScript = SignIn.accountScript

    /// 解析页面脚本里 `__config__.user` 的内容，未登录时为 nil
    @_spi(SiteAccess) public static func parseAccount(_ json: String) -> MyAccount? { PageConfig.account(json: json) }

    /// 读取页面内嵌的登录信息和分区，页面没有这段数据时为 nil
    @_spi(SiteAccess) public static func parsePageInfo(_ html: String) -> PageInfo? { PageConfig.read(html).map(PageConfig.pageInfo) }

    /// 账号密码登录，captcha 是验证框给的令牌，结果交给 [parsePasswordSignIn]
    @_spi(SiteAccess) public static func passwordSignInRequest(username: String, password: String, captcha: String) -> SiteRequest {
        SignIn.passwordRequest(username: username, password: password, captcha: captcha)
    }

    /// 账号密码登录之后的下一步，没登录成时抛出带站点原话的 [SiteRefusal]
    @_spi(SiteAccess) public static func parsePasswordSignIn(_ text: String) throws -> SignInReply { try SignIn.passwordReply(text) }

    /// 交两步验证码，结果交给 [parseOtpSignIn]
    @_spi(SiteAccess) public static func otpSignInRequest(code: String, session: TwoFactorSession) -> SiteRequest {
        SignIn.otpRequest(code: code, session: session)
    }

    /// 交两步验证码之后的下一步，没通过时抛出 [OtpRefusal]
    @_spi(SiteAccess) public static func parseOtpSignIn(_ text: String) throws -> SignInReply { try SignIn.otpReply(text) }

    /// 用发到邮箱的验证码登录，结果交给 [checkEmailSignedIn]
    @_spi(SiteAccess) public static func emailSignInRequest(email: String, code: String) -> SiteRequest { SignIn.emailRequest(email: email, code: code) }

    /// 站点拒绝时抛出带原话的 [SiteRefusal]
    @_spi(SiteAccess) public static func checkEmailSignedIn(_ text: String) throws { try SignIn.checkEmailSignedIn(text) }

    /// 让站点结束这次登录
    @_spi(SiteAccess) public static func signOutRequest() -> SiteRequest { SignIn.signOutRequest() }

    /// 短信动态验证：照网页生成这次要发的短信
    public static func smsChallenge() -> SmsChallenge { SignIn.smsChallenge() }

    /// 登录前检查用户名和密码填没填；没问题时为 nil，有问题时是给用户看的原因
    public static func credentialsProblem(username: String, password: String) -> String? { SignIn.credentialsProblem(username: username, password: password) }

    /// 核对短信前检查手机号，countryCode 不带加号；没问题时为 nil，有问题时是给用户看的原因
    public static func smsPhoneProblem(countryCode: String, number: String) -> String? { SignIn.smsPhoneProblem(countryCode: countryCode, number: number) }

    /// 问站点有没有收到 phone 发来的这条短信，结果交给 [parseSmsReceived]；phone 是国家码直接接着号码
    @_spi(SiteAccess) public static func smsCheckAddress(phone: String, challenge: SmsChallenge) -> SiteAddress {
        SignIn.smsCheckAddress(phone: phone, challenge: challenge)
    }

    @_spi(SiteAccess) public static func parseSmsReceived(_ text: String) throws -> Bool { try SignIn.smsReceived(text) }

    /// 站点收到短信以后用 phone 登录，结果交给 [checkSmsSignedIn]
    @_spi(SiteAccess) public static func smsSignInRequest(phone: String, challenge: SmsChallenge) -> SiteRequest {
        SignIn.smsSignInRequest(phone: phone, challenge: challenge)
    }

    /// 站点拒绝时抛出带原因的 [SiteRefusal]
    @_spi(SiteAccess) public static func checkSmsSignedIn(_ text: String) throws { try SignIn.checkSmsSignedIn(text) }

    /// 站点一直没收到这条短信时网页的说法
    public static let smsNotReceived = SignIn.smsNotReceived

    // MARK: 帖子

    /// 帖子列表地址，category 为 nil 时是首页
    @_spi(SiteAccess) public static func listUrl(category: String?, page: Int, sort: Sort) -> SiteAddress {
        Posts.listUrl(category: category, page: page, sort: sort)
    }

    /// 推荐阅读（站点的精品帖）列表地址，和首页的列表一个样子
    @_spi(SiteAccess) public static func awardUrl(page: Int, sort: Sort) -> SiteAddress { Posts.awardUrl(page: page, sort: sort) }

    /// 搜索地址，category 为 nil 时搜全部分区。只有登录后可用，未登录时站点会跳转到 Google；和找人共用 [searchInterval] 的限速
    @_spi(SiteAccess) public static func searchUrl(query: String, category: String?, page: Int) -> SiteAddress {
        Posts.searchUrl(query: query, category: category, page: page)
    }

    /// 搜帖子能选的分区，和网页搜索框里的一样
    public static func searchCategories(_ all: [Category]) -> [Category] { Posts.searchCategories(all) }

    @_spi(SiteAccess) public static func postUrl(postId: Int, page: Int) -> SiteAddress { Posts.pageUrl(postId: postId, page: page) }

    /// 帖子的网页地址，分享或用浏览器打开时用
    public static func postShareUrl(_ postId: Int) -> String { Posts.pageUrl(postId: postId, page: 1).url }

    @_spi(SiteAccess) public static func parsePostList(_ html: String, page: Int) -> PostListPage { PostListParser.parse(html, page: page) }

    /// 解析帖子页，页面没有帖子数据时为 nil
    @_spi(SiteAccess) public static func parsePost(_ html: String) -> PostPage? { PostPageParser.parse(html) }

    /// 楼层所在的页
    public static func pageOfFloor(_ floor: Int) -> Int { Posts.pageOfFloor(floor) }

    /// 这一页最后一层的楼层号
    public static func lastFloorOfPage(_ page: Int) -> Int { Posts.lastFloorOfPage(page) }

    /// 正文里的链接指向哪里
    public static func siteLink(_ url: String) -> SiteLink { SiteLinks.of(url) }

    /// 由已加载的楼层算出每层收到的回复
    public static func replies(_ comments: [Comment]) -> [Int: [ReplyEntry]] { collectReplies(comments) }

    /// 这个分区的帖子要不要查楼主的等级，看提不提醒交易风险；category 是分区的代号
    public static func checksOpLevel(_ category: String?) -> Bool { PostRisk.checks(category) }

    /// 楼主是 opLevel 级时一楼正文下面的交易风险提醒，网页上的原文；不用提醒时为 nil
    public static func postRiskAlert(category: String?, opLevel: Int) -> String? { PostRisk.alert(category, opLevel: opLevel) }

    /// 隐藏高权限帖：帖子要求的阅读等级比 level 高，没登录时 level 是 0
    public static func aboveLevel(_ limit: ReadLimit?, level: Int) -> Bool { ReadLimit.above(limit, level) }

    // MARK: 评论

    @_spi(SiteAccess) public static func newCommentRequest(postId: Int, content: String) -> SiteRequest { ContentApi.newRequest(postId: postId, content: content) }

    @_spi(SiteAccess) public static func editCommentRequest(commentId: Int, content: String) -> SiteRequest {
        ContentApi.editRequest(commentId: commentId, content: content)
    }

    /// 编辑主楼，站点要求同时带上标题和阅读权限
    @_spi(SiteAccess) public static func editPostRequest(postId: Int, title: String, readLimit: ReadLimit?, content: String) -> SiteRequest {
        ContentApi.editPostRequest(postId: postId, title: title, readLimit: readLimit, content: content)
    }

    @_spi(SiteAccess) public static func parseSubmit(_ text: String) throws -> SubmitResult { try ContentApi.submitted(text) }

    /// 给草稿追加"回复"按钮生成的标记（回复 name 在第 floor 层的话），草稿已经以这个标记结尾时不重复
    public static func withReply(_ draft: String, postId: Int, floor: Int, name: String) -> String {
        Draft.withReply(draft, postId: postId, floor: floor, name: name)
    }

    /// 给草稿追加"引用"按钮生成的内容，这一层要有作者名字
    public static func withQuote(_ draft: String, postId: Int, comment: Comment, zone: TimeZone = .current) -> String {
        Draft.withQuote(draft, postId: postId, comment: comment, zone: zone)
    }

    /// 草稿里"回复""引用"按钮写进去、指向帖子 postId 的回复标记和引用块，编辑框把它们显示成标签和卡片；不在帖子里（postId 为 nil）时没有
    public static func draftMarks(_ draft: String, postId: Int?) -> [DraftMark] {
        postId.map { Draft.marks(draft, postId: $0) } ?? []
    }

    // MARK: 发新帖

    /// 网页的发帖页，页面里带着分区和登录信息
    @_spi(SiteAccess) public static let newPostPage = Posting.page

    /// 发新帖的请求，category 是分区的代号
    @_spi(SiteAccess) public static func newPostRequest(title: String, category: String, readLimit: ReadLimit?, content: String) -> SiteRequest {
        ContentApi.newPostRequest(title: title, category: category, readLimit: readLimit, content: content)
    }

    /// 发新帖成功后新帖的 id，认不出时为 nil；站点拒绝时抛出 SiteRefusal
    @_spi(SiteAccess) public static func parseNewPost(_ text: String) throws -> Int? { try ContentApi.published(text) }

    /// 点发布时照网页检查，有问题时是网页的提示原话，没问题时为 nil
    public static func newPostProblem(title: String, category: Category?) -> String? { Posting.problem(title: title, category: category) }

    /// 发到这个板块要先确认的扣费说明（网页原话），不用确认时为 nil
    public static func newPostFee(_ category: Category) -> String? { Posting.fee(category) }

    /// 编辑主楼点发送时照网页检查，有问题时是网页的提示原话，没问题时为 nil
    public static func editPostProblem(title: String) -> String? { Posting.editProblem(title: title) }

    /// 编辑主楼时阅读限制从 before 改成 after 要先确认的扣费说明（网页原话），不用确认时为 nil
    public static func editPostFee(before: ReadLimit?, after: ReadLimit?) -> String? { Posting.editFee(before: before, after: after) }

    /// 发帖能选的板块
    public static func postingCategories(_ all: [Category]) -> [Category] { Posting.categories(all) }

    /// 等级是 myLevel 时能选的阅读限制，nil 是公开
    public static func readLimitChoices(myLevel: Int) -> [ReadLimit?] { Posting.readLimits(myLevel: myLevel) }

    /// 阅读限制在网页发帖页上的写法：公开、Lv1、私有
    public static func readLimitText(_ limit: ReadLimit?) -> String { Posting.readLimitText(limit) }

    /// 发帖页下面的"重要提醒"，网页原文
    public static var postingNotice: PostingNotice { Posting.notice }

    // MARK: 表态和收藏

    @_spi(SiteAccess) public static func reactionRequest(commentId: Int, reaction: Reaction) -> SiteRequest { Reactions.request(commentId, reaction) }

    @_spi(SiteAccess) public static func parseReaction(_ text: String) throws -> ReactionResult { try Reactions.result(text) }

    /// 已经对这层表过这个态时网页提示的话，没表过时为 nil
    public static func alreadyReacted(_ comment: Comment, _ reaction: Reaction) -> String? { Reactions.already(comment, reaction) }

    /// 投喂鸡腿前问的话，看今天还有没有免费的
    public static func likeQuestion(_ freeLikes: FreeLikes) -> String { Reactions.likeQuestion(freeLikes) }

    /// 反对前问的话
    public static func dislikeQuestion() -> String { Reactions.dislikeQuestion }

    /// 自己的收藏，站点只给登录的账号自己看
    @_spi(SiteAccess) public static func collectionsUrl(page: Int) -> SiteAddress { Collections.listUrl(page) }

    @_spi(SiteAccess) public static func parseCollections(_ text: String, page: Int) throws -> ItemsPage<MemberPost, Int> {
        try Collections.posts(text, page: page)
    }

    @_spi(SiteAccess) public static func collectRequest(postId: Int, collected: Bool) -> SiteRequest { Collections.request(postId, collected: collected) }

    @_spi(SiteAccess) public static func parseCollect(_ text: String) throws -> CollectResult { try Collections.result(text) }

    // MARK: 投票

    /// 投票的内容和票数
    @_spi(SiteAccess) public static func voteUrl(_ id: Int) -> SiteAddress { Votes.infoUrl(id) }

    @_spi(SiteAccess) public static func parseVote(_ text: String) throws -> VoteInfo { try Votes.parseInfo(text) }

    /// 创建投票，站点要求至少一个选项，标题和选项都不能为空
    @_spi(SiteAccess) public static func createVoteRequest(title: String, multiple: Bool, isPublic: Bool, options: [String]) -> SiteRequest {
        Votes.createRequest(title: title, multiple: multiple, isPublic: isPublic, options: options)
    }

    @_spi(SiteAccess) public static func parseCreatedVote(_ text: String) throws -> Int { try Votes.parseCreated(text) }

    @_spi(SiteAccess) public static func castVoteRequest(_ optionIds: [Int]) -> SiteRequest { Votes.castRequest(optionIds) }

    /// 投票插入正文的写法
    public static func voteSnippet(_ id: Int) -> String { Votes.snippet(id) }

    /// 投票的链接（nsapp://vote?id=编号），正文里就是这样写的
    public static func voteLink(_ id: Int) -> String { Votes.link(id) }

    /// 生成投票前照网页的检查，没问题时为 nil，有问题时是网页的原话
    public static func voteProblem(title: String, options: [String]) -> String? { Votes.problem(title: title, options: options) }

    /// 创建投票前网页弹出的确认
    public static var voteConfirm: Confirmation { Votes.createConfirm }

    // MARK: 抽奖

    /// 抽奖生成页点"生成链接"时照网页的检查，post、count、start 是填的字，没问题时为 nil，有问题时是网页的原话
    public static func lotteryProblem(post: String, count: String, start: String) -> String? { Lottery.problem(post: post, count: count, start: start) }

    /// 生成页填的字过了检查时的这次抽奖，revealTime 是开奖时间的毫秒数，removeDuplicated 是"楼层去重"；没填好时为 nil，原因见 [lotteryProblem]
    public static func lotteryDraw(post: String, revealTime: Int, count: String, start: String, removeDuplicated: Bool) -> LotteryDraw? {
        Lottery.draw(post: post, revealTime: revealTime, count: count, start: start, removeDuplicated: removeDuplicated)
    }

    /// 开奖链接，网页"复制"复制的就是它
    public static func lotteryLink(_ draw: LotteryDraw) -> String { Lottery.link(draw) }

    /// 开奖链接的 markdown 写法 `[开奖链接](链接)`，插进正文的和网页"复制为markdown"复制的都是它
    public static func lotterySnippet(_ draw: LotteryDraw) -> String { Lottery.snippet(draw) }

    /// 开奖页打开时，没到开奖时间网页写的话
    public static let lotteryWaiting = "未到开奖时间"

    /// 到没到开奖时间，now 是现在的毫秒数
    public static func lotteryRevealed(_ draw: LotteryDraw, now: Int = Int(Date().timeIntervalSince1970 * 1000)) -> Bool { Lottery.revealed(draw, now: now) }

    /// 开奖时刻帖子的楼层名单，结果交给 [parseLotteryFloors]
    @_spi(SiteAccess) public static func lotteryFloorsUrl(_ draw: LotteryDraw) -> SiteAddress { Lottery.floorsUrl(draw) }

    @_spi(SiteAccess) public static func parseLotteryFloors(_ text: String) throws -> [LotteryFloor] { try Lottery.floors(text) }

    /// 开奖用的公开随机数（drand，站点以外的地址），结果交给 [parseLotteryRandomness]
    @_spi(SiteAccess) public static func lotteryRandomnessUrl(_ draw: LotteryDraw) -> String { Lottery.randomnessUrl(draw) }

    @_spi(SiteAccess) public static func parseLotteryRandomness(_ text: String) throws -> String { try Lottery.randomness(text) }

    /// 用楼层名单和随机数算出中奖名单，和网页一样
    public static func drawLottery(_ draw: LotteryDraw, floors: [LotteryFloor], randomness: String) -> [LotteryEntry] {
        Lottery.draw(draw, floors: floors, randomness: randomness)
    }

    /// 名单上方那句：中了、没中，还是没登录，me 为 nil 是没登录
    public static func lotteryOutcome(_ entries: [LotteryEntry], me: Int?) -> LotteryOutcome { Lottery.outcome(entries, me: me) }

    /// 开奖时间（毫秒）按手机的时区写成网页的样子（年-月-日 时:分:秒）
    public static func lotteryTimeText(_ revealTime: Int) -> String { Lottery.timeText(revealTime, zone: .current) }

    /// 网页"生成@消息"拼出的那段文字，有中奖的人不知道名字时为 nil
    public static func lotteryAtMessage(postId: Int, entries: [LotteryEntry]) -> String? { Lottery.atMessage(postId: postId, entries: entries) }

    // MARK: 消息

    /// 系统通知是这个账号发来的私信
    public static let systemUid = Inbox.systemUid

    /// 未读数
    @_spi(SiteAccess) public static let unreadUrl = Inbox.unreadUrl
    /// 别人在我的帖子下的评论，网页叫"回复主题"
    @_spi(SiteAccess) public static let replyListUrl = Inbox.replyListUrl
    /// 正文标记了我的评论，"回复"和"引用"按钮都算
    @_spi(SiteAccess) public static let mentionListUrl = Inbox.mentionListUrl
    /// 私信对话列表
    @_spi(SiteAccess) public static let conversationListUrl = Inbox.conversationListUrl

    /// 和某人的私信内容，uid 为 [systemUid] 时是系统通知
    @_spi(SiteAccess) public static func chatUrl(_ uid: Int) -> SiteAddress { Inbox.chatUrl(uid) }

    /// 签名里常见的私信链接：说明是"私信"，地址是网页上和 uid 私信的页面，别人点了就打开和他的私信
    public static func chatLinkMarkdown(_ uid: Int) -> String { "[私信](\(Inbox.chatPage(uid)))" }

    @_spi(SiteAccess) public static func parseUnread(_ text: String) throws -> UnreadCounts { try Inbox.unread(text) }

    @_spi(SiteAccess) public static func parseConversations(_ text: String, myUid: Int) throws -> [Conversation] { try Inbox.conversations(text, myUid: myUid) }

    @_spi(SiteAccess) public static func parseSystemNotices(_ text: String) throws -> [SystemNotice] { try SystemNotices.parse(text) }

    /// 合并"回复主题"和"@我"，同一条评论在两个列表里都有时合成一条，按时间从新到旧
    @_spi(SiteAccess) public static func parseCommentNotices(replies: String, mentions: String) throws -> [CommentNotice] {
        try Inbox.commentNotices(replies: replies, mentions: mentions)
    }

    @_spi(SiteAccess) public static func parseChat(_ text: String) throws -> Chat { try Inbox.chat(text) }

    /// 一条私信显示的内容，和站点取回来时的显示规则一致
    public static func messageBlocks(_ text: String, markdown: Bool) -> [Block] { Inbox.blocks(text, markdown: markdown) }

    /// 评论和我的关系。还没取到评论内容时只能从所在列表判断
    @_spi(SiteAccess) public static func relation(_ notice: CommentNotice, _ snippet: FloorSnippet?, myName: String?) -> CommentRelation {
        Inbox.relation(notice, snippet, myName: myName)
    }

    /// 评论回复或引用了我的那一层，通知里要显示我的原话；指向主楼或者没有时为 nil
    public static func originalFloor(_ snippet: FloorSnippet?, myName: String?) -> Int? { Inbox.originalFloor(snippet, myName: myName) }

    /// 通知里要显示的楼层内容
    @_spi(SiteAccess) public static func snippet(_ comment: Comment, title: String) -> FloorSnippet { Snippets.of(comment, title: title) }

    @_spi(SiteAccess) public static func markRepliesViewed(_ ids: [Int]) -> SiteRequest { Inbox.markRepliesViewed(ids) }

    @_spi(SiteAccess) public static func markMentionsViewed(_ ids: [Int]) -> SiteRequest { Inbox.markMentionsViewed(ids) }

    @_spi(SiteAccess) public static func markFloorRepliesViewed(_ commentIds: [Int]) -> SiteRequest { Inbox.markFloorRepliesViewed(commentIds) }

    @_spi(SiteAccess) public static func markMessagesViewed(_ ids: [Int]) -> SiteRequest { Inbox.markMessagesViewed(ids) }

    @_spi(SiteAccess) public static func sendMessageRequest(receiverUid: Int, content: String, markdown: Bool) -> SiteRequest {
        Inbox.sendRequest(receiverUid: receiverUid, content: content, markdown: markdown)
    }

    // MARK: 用户

    public static func avatarUrl(_ uid: Int) -> String { Members.avatarUrl(uid) }

    /// 是不是用户头像的地址：头像地址不变、图会换，要照站点给的有效期存
    public static func isAvatarUrl(_ url: String) -> Bool { Members.isAvatarUrl(url) }

    /// 是不是站点的头像或表情：各处反复用到的小图，和帖子里的照片分开存
    public static func isAvatarOrStickerUrl(_ url: String) -> Bool { Members.isAvatarUrl(url) || Stickers.isStickerUrl(url) }

    /// 网页上 @名字 链到的地址，名字完全一样的用户存在时跳转到这个人的主页，不存在时 404
    @_spi(SiteAccess) public static func memberByNameUrl(_ name: String) -> SiteAddress { Members.byNameUrl(name) }

    /// 用户主页的网页地址，分享时用
    public static func memberShareUrl(_ uid: Int) -> String { Members.spaceUrl(uid).url }

    /// 用户信息，带上个人说明页
    @_spi(SiteAccess) public static func memberUrl(_ uid: Int) -> SiteAddress { Members.infoUrl(uid) }

    /// 只查一个人的等级的地址
    @_spi(SiteAccess) public static func memberLevelUrl(_ uid: Int) -> SiteAddress { Members.levelUrl(uid) }

    /// 用户的主题帖和评论，一页一页往后取，取到空的一页就是没有了
    @_spi(SiteAccess) public static func memberPostsUrl(_ uid: Int, page: Int) -> SiteAddress { Members.postsUrl(uid, page: page) }

    @_spi(SiteAccess) public static func memberCommentsUrl(_ uid: Int, page: Int) -> SiteAddress { Members.commentsUrl(uid, page: page) }

    /// 我关注的人和关注我的人，一次给出全部
    @_spi(SiteAccess) public static let followingUrl = Members.followingUrl
    @_spi(SiteAccess) public static let followersUrl = Members.followersUrl

    /// 按名字找人，名字里包含这段文字就算，不分大小写。要登录，和搜帖子共用 [searchInterval] 的限速
    @_spi(SiteAccess) public static func findMembersUrl(_ name: String) -> SiteAddress { Members.findUrl(name) }

    /// 站点的找人和搜帖子共用一个限速：两次之间至少隔这么久，太快时返回 429 和"每隔2秒可以操作一次"（2026-11-17 实测，找人后 0.5 秒搜帖子被拒）
    public static let searchInterval: Duration = .seconds(2)

    @_spi(SiteAccess) public static func parseMember(_ text: String) throws -> Member { try Members.member(text) }

    @_spi(SiteAccess) public static func parseMemberLevel(_ text: String) throws -> Int { try Members.level(text) }

    /// 按名字找人的结果、我关注的人和关注我的人
    @_spi(SiteAccess) public static func parseMemberList(_ text: String) throws -> [MemberSummary] { try Members.list(text) }

    @_spi(SiteAccess) public static func parseMemberPosts(_ text: String, page: Int) throws -> ItemsPage<MemberPost, Int> { try Members.posts(text, page: page) }

    @_spi(SiteAccess) public static func parseMemberComments(_ text: String, page: Int) throws -> ItemsPage<MemberComment, Int> {
        try Members.comments(text, page: page)
    }

    @_spi(SiteAccess) public static func followRequest(_ uid: Int, followed: Bool) -> SiteRequest { Members.followRequest(uid, followed: followed) }

    /// level 级、有 coin 个鸡腿时的等级进度，和网页的进度页一致
    public static func levelProgress(level: Int, coin: Int) -> LevelProgress { Levels.progress(level: level, coin: coin) }

    // MARK: 我的资料

    /// 我的 Bio、签名、Readme
    @_spi(SiteAccess) public static func introductionUrl(_ uid: Int) -> SiteAddress { Introductions.url(uid) }

    @_spi(SiteAccess) public static func parseIntroduction(_ text: String) throws -> Introduction { try Introductions.parse(text) }

    /// 三项一起交，和网页设置页一样
    @_spi(SiteAccess) public static func introductionRequest(_ introduction: Introduction) -> SiteRequest { Introductions.request(introduction) }

    /// 站点拒绝时抛出 [SiteRefusal]，站点没说原因时用网页的"更新失败"
    @_spi(SiteAccess) public static func checkIntroductionSaved(_ text: String) throws { try Introductions.checkSaved(text) }

    /// 存好后网页的提示
    public static let introductionSaved = Introductions.saved

    /// 交之前照网页检查签名，有问题时是网页的提示原话，没问题时为 nil
    public static func signatureProblem(_ signature: String) -> String? { Introductions.signatureProblem(signature) }

    /// 签名在帖子里的样子：Markdown 转成的一段文字，和楼层下面的签名一样拍平成一段
    public static func signatureInlines(_ markdown: String) -> [Inline] { Markdown.blocks(markdown).flatInlines() }

    /// 内容的纯文字，给只能放文字的地方用（比如手机的系统通知）：表情写成短代码，图片、投票写成 [图片]、[投票]
    public static func plainText(_ blocks: [Block]) -> String { blocks.plainText() }

    /// 通知里楼层内容的纯文字，写法同上
    public static func plainText(_ snippet: FloorSnippet) -> String { snippet.inlines.plainText() }

    /// 头像裁成的边长
    public static let avatarSize = Avatars.size

    /// 选的文件能不能当头像，type 是文件类型，bytes 是文件大小；有问题时是网页的提示原话
    public static func avatarFileProblem(type: String?, bytes: Int) -> String? { Avatars.fileProblem(type: type, bytes: bytes) }

    /// 原图的像素够不够裁头像，不够时是网页的提示原话
    public static func avatarSizeProblem(width: Int, height: Int) -> String? { Avatars.sizeProblem(width: width, height: height) }

    /// 头像传好后网页的提示
    public static let avatarUploaded = Avatars.uploadedText

    /// 上传裁好的头像，png 是 [avatarSize] 见方的 PNG
    @_spi(SiteAccess) public static func avatarRequest(png: Data) -> SiteRequest { Avatars.request(png: png) }

    /// 按上传的状态码判断成没成，没成时抛出带网页原话的 [SiteRefusal]
    @_spi(SiteAccess) public static func checkAvatarUploaded(status: Int) throws { try Avatars.checkUploaded(status: status) }

    // MARK: 账号与安全

    /// 设置页（[settingPage]）内嵌的登录信息里的联系方式：绑定的邮箱、绑没绑 Telegram；读不出登录信息时抛出 [UnreadableReply]
    @_spi(SiteAccess) public static func parseContact(_ html: String) throws -> SettingContact {
        guard let config = PageConfig.read(html) else { throw UnreadableReply() }
        return AccountSecurity.contact(config)
    }

    /// 绑定 Telegram 时登录组件要的机器人编号
    @_spi(SiteAccess) public static let telegramBotUrl = TelegramLink.botIdUrl

    @_spi(SiteAccess) public static func parseTelegramBot(_ text: String) throws -> String { try TelegramLink.botId(text) }

    /// 绑定的 Telegram 账号的名字和头像
    @_spi(SiteAccess) public static let telegramAccountUrl = TelegramLink.accountUrl

    @_spi(SiteAccess) public static func parseTelegramName(_ text: String) throws -> String { try TelegramLink.name(text) }

    /// 在站点网页里取 Telegram 授权的脚本，见 [TelegramLink.authScript]
    @_spi(SiteAccess) public static func telegramAuthScript(bridge: String, botId: String) -> String { TelegramLink.authScript(bridge: bridge, botId: botId) }

    @_spi(SiteAccess) public static func telegramBindRequest(_ authData: String) -> SiteRequest { TelegramLink.bindRequest(authData) }

    @_spi(SiteAccess) public static func checkTelegramBound(_ text: String) throws { try TelegramLink.checkBound(text) }

    @_spi(SiteAccess) public static func telegramUnbindRequest() -> SiteRequest { TelegramLink.unbindRequest() }

    @_spi(SiteAccess) public static func checkTelegramUnbound(_ text: String) throws { try TelegramLink.checkUnbound(text) }

    /// 网页的提示：绑定成功、解绑成功、绑定失败
    public static let telegramBound = TelegramLink.bound
    public static let telegramUnbound = TelegramLink.unbound
    public static let telegramBindFailed = TelegramLink.bindFailed

    /// 新密码的要求，网页的原话
    public static let passwordHint = AccountSecurity.passwordHint

    /// 改好后网页的提示
    public static let passwordChanged = AccountSecurity.passwordChanged

    /// 用原密码改之前照网页检查，有问题时是给用户看的原因，没问题时为 nil
    public static func passwordProblem(oldPassword: String, password: String, again: String) -> PasswordProblem? {
        AccountSecurity.passwordProblem(oldPassword: oldPassword, password: password, again: again)
    }

    /// 用邮箱验证码改之前照网页检查，有问题时是给用户看的原因，没问题时为 nil
    public static func passwordByEmailProblem(code: String, password: String, again: String) -> PasswordProblem? {
        AccountSecurity.passwordByEmailProblem(code: code, password: password, again: again)
    }

    @_spi(SiteAccess) public static func passwordRequest(oldPassword: String, password: String) -> SiteRequest {
        AccountSecurity.passwordRequest(oldPassword: oldPassword, password: password)
    }

    @_spi(SiteAccess) public static func passwordByEmailRequest(code: String, password: String) -> SiteRequest {
        AccountSecurity.passwordByEmailRequest(code: code, password: password)
    }

    /// 站点拒绝时抛出带原因的 [SiteRefusal]
    @_spi(SiteAccess) public static func checkPasswordChanged(_ text: String) throws { try AccountSecurity.checkPasswordChanged(text) }

    /// 让站点把验证码发到 email，token 是这一次人机验证给的
    @_spi(SiteAccess) public static func emailCodeRequest(email: String, use: EmailCodeUse, token: String) -> SiteRequest {
        AccountSecurity.emailCodeRequest(email: email, use: use, token: token)
    }

    /// 站点拒绝时抛出带原因的 [SiteRefusal]
    @_spi(SiteAccess) public static func checkEmailCodeSent(_ text: String) throws { try AccountSecurity.checkEmailCodeSent(text) }

    /// 站点表单里验证框（Cloudflare Turnstile）的 sitekey，只在 nodeseek.com 的页面上能用
    @_spi(SiteAccess) public static let humanCheckSiteKey = "0x4AAAAAAAaNy7leGjewpVyR"

    /// 站点加载验证框的脚本，由页面自己决定什么时候画框
    @_spi(SiteAccess) public static let humanCheckScript = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit"

    /// 验证码发出去之后网页的提示
    public static let emailCodeSent = AccountSecurity.emailCodeSent

    /// 发过一次验证码，要隔这么多秒才能再发，和网页一样
    public static let emailCodeIntervalSeconds = AccountSecurity.emailCodeIntervalSeconds

    /// 改邮箱成功后网页的提示
    public static let emailChanged = AccountSecurity.emailChanged

    /// 发验证码前照网页检查邮箱，没问题时为 nil，有问题时是网页的原话
    public static func emailAddressProblem(_ email: String) -> String? { AccountSecurity.emailAddressProblem(email) }

    /// 改邮箱之前照网页检查，没问题时为 nil
    public static func emailProblem(code: String, password: String) -> EmailProblem? { AccountSecurity.emailProblem(code: code, password: password) }

    /// 换绑定的邮箱，code 是发到新邮箱的验证码，结果交给 [checkEmailChanged]
    @_spi(SiteAccess) public static func emailRequest(email: String, code: String, password: String) -> SiteRequest {
        AccountSecurity.emailRequest(email: email, code: code, password: password)
    }

    @_spi(SiteAccess) public static func checkEmailChanged(_ text: String) throws { try AccountSecurity.checkEmailChanged(text) }

    /// 两步验证开没开
    @_spi(SiteAccess) public static let otpStatusUrl = AccountSecurity.otpStatusUrl

    /// 站点没说开没开时抛出 [SiteRefusal]
    @_spi(SiteAccess) public static func parseOtpEnabled(_ text: String) throws -> Bool { try AccountSecurity.otpEnabled(text) }

    /// 最近登录的地址和时间，结果交给 [parseSignInHistory]
    @_spi(SiteAccess) public static let signInHistoryUrl = AccountSecurity.signInHistoryUrl

    @_spi(SiteAccess) public static func parseSignInHistory(_ text: String) throws -> [SignInRecord] { try AccountSecurity.signInHistory(text) }

    /// 启用、关闭两步验证之前照网页检查账户密码，有问题时是给用户看的原因，没问题时为 nil
    public static func otpPasswordProblem(_ password: String) -> String? { AccountSecurity.otpPasswordProblem(password) }

    /// 启用（enable 为 true）或关闭两步验证
    @_spi(SiteAccess) public static func otpRequest(enable: Bool, password: String) -> SiteRequest { AccountSecurity.otpRequest(enable: enable, password: password) }

    /// 启用成功时站点给的密钥和 otpauth 链接，站点拒绝时抛出带原因的 [SiteRefusal]
    @_spi(SiteAccess) public static func parseOtpCreated(_ text: String) throws -> OtpSecret { try AccountSecurity.otpCreated(text) }

    /// 站点拒绝时抛出带原因的 [SiteRefusal]
    @_spi(SiteAccess) public static func checkOtpRemoved(_ text: String) throws { try AccountSecurity.checkOtpRemoved(text) }

    // MARK: 屏蔽

    /// 我的屏蔽名单
    @_spi(SiteAccess) public static let blockListUrl = Blocks.listUrl

    @_spi(SiteAccess) public static func parseBlockList(_ text: String) throws -> [SiteUser] { try Blocks.list(text) }

    /// 按名字屏蔽一个人，和网页设置里的"添加屏蔽"一样
    @_spi(SiteAccess) public static func blockRequest(_ name: String) -> SiteRequest { Blocks.addRequest(name) }

    @_spi(SiteAccess) public static func unblockRequest(_ uid: Int) -> SiteRequest { Blocks.removeRequest(uid) }

    // MARK: 自定义首页版块

    /// 我在自定义首页版块里选过的
    @_spi(SiteAccess) public static let homeSectionsUrl = HomeSections.url

    /// 能选的分区和现在显不显示，categories 是站点页面带的分区
    @_spi(SiteAccess) public static func parseHomeSections(_ text: String, categories: [Category]) throws -> [HomeSection] {
        try HomeSections.sections(text, categories: categories)
    }

    /// 让一个分区在首页"全部"里显示或不显示，和网页设置里拨一下开关一样
    @_spi(SiteAccess) public static func homeSectionRequest(category: String, shown: Bool) -> SiteRequest { HomeSections.request(category: category, shown: shown) }

    /// 站点拒绝时抛出 [SiteRefusal]，站点没说原因时用网页的"更新服务器端配置失败"
    @_spi(SiteAccess) public static func checkHomeSectionSaved(_ text: String) throws { try HomeSections.checkSaved(text) }

    // MARK: 合作商家和友站链接

    /// 网页的合作商家页，结果交给 [parseProviders]
    @_spi(SiteAccess) public static let providersPage = Partners.providersPage

    @_spi(SiteAccess) public static func parseProviders(_ html: String) throws -> ProvidersPage { try Partners.providers(html) }

    /// 网页的友站链接页，结果交给 [parseFriends]
    @_spi(SiteAccess) public static let friendsPage = Partners.friendsPage

    @_spi(SiteAccess) public static func parseFriends(_ html: String) throws -> FriendsPage { try Partners.friends(html) }

    // MARK: 管理记录

    /// 站点的管理记录，page 从 1 开始，要登录
    @_spi(SiteAccess) public static func rulingsUrl(_ page: Int) -> SiteAddress { Rulings.url(page) }

    /// 动作里的版块名从 categories 里找，找不到时写站点给的版块代号
    @_spi(SiteAccess) public static func parseRulings(_ text: String, page: Int, categories: [Category]) throws -> ItemsPage<Ruling, Int> {
        try Rulings.page(text, page: page, categories: categories)
    }

    /// 管理记录的时间，照网页写成 zone 时区的"2026/11/14 11:40:00"
    public static func rulingTimeText(_ time: Date, zone: TimeZone) -> String { SiteTime.text(time, zone: zone) }

    // MARK: 鸡腿和星辰

    /// 我的鸡腿流水，page 从 1 开始
    @_spi(SiteAccess) public static func coinRecordsUrl(_ page: Int) -> SiteAddress { Ledgers.coinsUrl(page) }

    @_spi(SiteAccess) public static func parseCoinRecords(_ text: String, page: Int) throws -> ItemsPage<CoinRecord, Int> { try Ledgers.coins(text, page: page) }

    /// uid 的星辰流水，before 是上一页给的游标，第一页为 nil
    @_spi(SiteAccess) public static func stardustRecordsUrl(_ uid: Int, before: Int?) -> SiteAddress { Ledgers.stardustUrl(uid, before: before) }

    @_spi(SiteAccess) public static func parseStardustRecords(_ text: String) throws -> ItemsPage<StardustRecord, Int> { try Ledgers.stardust(text) }

    /// 转账前向站点确认收款人
    @_spi(SiteAccess) public static func transferPrepareRequest(_ uid: Int) -> SiteRequest { Stardust.prepareRequest(uid) }

    /// 站点确认的收款人名字，转账确认框里用它
    @_spi(SiteAccess) public static func parseTransferReceiver(_ text: String) throws -> String { try Stardust.receiver(text) }

    /// 给 uid 转 amount 星辰，转出后不可退回，回复交给 [checkTransferred]
    @_spi(SiteAccess) public static func transferRequest(_ uid: Int, amount: Int) -> SiteRequest { Stardust.sendRequest(uid, amount: amount) }

    @_spi(SiteAccess) public static func checkTransferred(_ text: String) throws { try Stardust.checkSent(text) }

    // MARK: 收款码

    /// 收款码插入正文的写法，memberId 是收款人，也就是生成它的我；refId、amount 是生成页填的字，不是正文里认得出的数字时为 nil
    @_spi(SiteAccess) public static func receiveSnippet(memberId: Int, refId: String, description: String, amount: String, onetime: Bool) -> String? {
        ReceiveCodes.snippet(memberId: memberId, refId: refId, description: description, amount: amount, onetime: onetime)
    }

    /// 生成收款码时 Ref ID 的默认值，和网页一样是随机的
    public static func newReceiveRefId() -> Int { ReceiveCodes.newRefId() }

    /// 生成收款码时备注的默认值
    public static let defaultReceiveDescription = ReceiveCodes.defaultDescription

    /// 收款码收到的所有付款，结果交给 [parseReceivedPayments]
    @_spi(SiteAccess) public static func receivePaymentsUrl(_ code: ReceiveCode) -> SiteAddress { ReceiveCodes.paymentsUrl(code) }

    /// 付款记录的条数和收到的星辰
    @_spi(SiteAccess) public static func parseReceivedPayments(_ text: String) throws -> ReceivedPayments { try ReceiveCodes.received(text) }

    /// 收款码里 me 付的记录，结果交给 [parseReceivePaid]
    @_spi(SiteAccess) public static func myReceivePaymentsUrl(_ code: ReceiveCode, me: Int) -> SiteAddress { ReceiveCodes.myPaymentsUrl(code, me: me) }

    @_spi(SiteAccess) public static func parseReceivePaid(_ text: String) throws -> Bool { try ReceiveCodes.paid(text) }

    /// 按收款码付款前向站点确认收款人，结果交给 [parsePaymentReceiver]
    @_spi(SiteAccess) public static func paymentPrepareRequest(_ code: ReceiveCode) -> SiteRequest { Stardust.prepareRequest(code.memberId) }

    /// 站点确认的收款人名字，付款面板里用它
    @_spi(SiteAccess) public static func parsePaymentReceiver(_ text: String) throws -> String? { try Stardust.paymentReceiver(text) }

    /// 按收款码付款，转出后不可退回，回复交给 [checkPaid]
    @_spi(SiteAccess) public static func payRequest(_ code: ReceiveCode) -> SiteRequest { Stardust.payRequest(code) }

    @_spi(SiteAccess) public static func checkPaid(_ text: String) throws { try Stardust.checkPaid(text) }

    // MARK: 签到

    /// 今天的进度要读两份：今日进度和签到排行榜第 1 页
    @_spi(SiteAccess) public static let todayProgressUrl = Attendance.progressUrl

    @_spi(SiteAccess) public static func parseTodayProgress(_ progress: String, board: CheckInBoard) throws -> TodayProgress {
        try Attendance.today(progress: progress, board: board)
    }

    /// 投喂鸡腿前查今天的免费次数
    @_spi(SiteAccess) public static let freeLikeUrl = Attendance.freeLikeUrl

    @_spi(SiteAccess) public static func parseFreeLikes(_ text: String) throws -> FreeLikes { try Attendance.freeLikes(text) }

    /// 签到
    @_spi(SiteAccess) public static func checkInRequest(_ kind: CheckInKind) -> SiteRequest { Attendance.checkInRequest(kind) }

    @_spi(SiteAccess) public static func parseCheckIn(_ text: String) throws -> CheckInResult { try Attendance.checkIn(text) }

    /// 今天签到排行榜的第 page 页（从 1 起）
    @_spi(SiteAccess) public static func checkInBoardUrl(_ page: Int) -> SiteAddress { Attendance.boardUrl(page) }

    @_spi(SiteAccess) public static func parseCheckInBoard(_ text: String, page: Int) throws -> CheckInBoard { try Attendance.board(text, page: page) }

    /// 网页排行榜页上的字：签过时的那句、没签时的那句、排行榜的标题、两个按钮
    public static func checkInSignedText(gain: Int, order: Int) -> String { Attendance.signedText(gain: gain, order: order) }
    public static let checkInUnsigned = Attendance.unsigned
    public static let checkInBoardTitle = Attendance.boardTitle
    public static func checkInKindText(_ kind: CheckInKind) -> String { Attendance.kindText(kind) }

    // MARK: 邀请码

    /// 我的邀请码，page 从 1 开始
    @_spi(SiteAccess) public static func inviteCodesUrl(_ page: Int) -> SiteAddress { Invites.listUrl(page) }

    @_spi(SiteAccess) public static func parseInviteCodes(_ text: String, page: Int) throws -> ItemsPage<InviteCode, Int> { try Invites.list(text, page: page) }

    /// 现在能用什么买邀请码、各要多少
    @_spi(SiteAccess) public static let invitePricesUrl = Invites.pricesUrl

    @_spi(SiteAccess) public static func parseInvitePrices(_ text: String) throws -> [InvitePayment: Int] { try Invites.prices(text) }

    @_spi(SiteAccess) public static func buyInviteRequest(_ payment: InvitePayment) -> SiteRequest { Invites.buyRequest(payment) }

    /// 买邀请码的回复，返回买完剩下的鸡腿或星辰
    @_spi(SiteAccess) public static func parseInviteBought(_ text: String, payment: InvitePayment) throws -> Int? { try Invites.bought(text, payment: payment) }

    // MARK: 编辑器

    /// 编辑器里能选的表情
    public static var stickerGroups: [StickerGroup] { Stickers.pickable }

    /// 工具栏按钮改写后的文字和选中范围
    public static func format(_ text: EditorText, _ format: Format) -> EditorText { Formatting.apply(text, format) }

    /// 插入一个提示块，写法见 [Formatting.alert]
    public static func alert(_ text: EditorText, kind: AlertKind, fold: AlertFold) -> EditorText { Formatting.alert(text, kind: kind, fold: fold) }

    /// 在光标处插入一段内容，替换选中的文字
    public static func insert(_ text: EditorText, _ snippet: String) -> EditorText { Formatting.insert(text, snippet) }

    /// 表情插入正文的写法，两边留空格，和网页一致
    public static func stickerSnippet(_ sticker: EditorSticker) -> String { Stickers.snippet(sticker) }

    /// 发帖、回帖时预览的内容，按站点帖子的 Markdown 规则显示，提示块、折叠块、标签页和发出去以后一样；postId 是写在哪个帖子里，
    /// 引用它某一层的显示成楼层引用，回复它某一层的标记和编辑框里一样显示成回复标签，发新帖时为 nil
    public static func previewBlocks(_ markdown: String, postId: Int?) -> [Block] { Markdown.postBlocks(markdown, postId: postId).map(markReplies) }

    /// 用户主页的说明，和网页一样用不带插件的 Markdown 规则，提示块这些写法照原样显示
    public static func readmeBlocks(_ markdown: String) -> [Block] { Markdown.blocks(markdown) }

    // MARK: 图床

    /// 向 NodeSeek 要一份给 NodeImage 的授权，结果交给 [parseImageGrant]
    @_spi(SiteAccess) public static let imageGrantUrl = NodeImage.grantUrl

    /// NodeSeek 给的授权，不给时抛出带它原话的 [SiteRefusal]
    @_spi(SiteAccess) public static func parseImageGrant(_ text: String) throws -> ImageGrant { try NodeImage.parseGrant(text) }

    /// 把授权交给 NodeImage 核对，核对过就登录了：发到这个地址，内容是 [imageVerifyBody]，回答交给 [imageVerifyProblem]
    @_spi(SiteAccess) public static let imageVerifyUrl = NodeImage.verifyUrl

    /// NodeImage 接口的域名
    @_spi(SiteAccess) public static let imageApiHost = NodeImage.apiHost

    /// NodeImage 存图片的域名，传上去的图片和缩略图都在这里
    @_spi(SiteAccess) public static let imageCdnHost = NodeImage.cdnHost

    @_spi(SiteAccess) public static func imageVerifyBody(_ grant: ImageGrant) -> String { NodeImage.verifyBody(grant) }

    /// 登录了时为 nil，否则是给用户看的原因
    @_spi(SiteAccess) public static func imageVerifyProblem(status: Int, text: String) -> String? { NodeImage.verifyProblem(status: status, text: text) }

    /// 登录后取上传密钥的地址
    @_spi(SiteAccess) public static let imageKeyUrl = NodeImage.apiKeyUrl
    @_spi(SiteAccess) public static let imageUploadUrl = NodeImage.uploadUrl

    /// 上传时放密钥的请求头和放图片的表单字段
    @_spi(SiteAccess) public static let imageKeyHeader = NodeImage.keyHeader
    @_spi(SiteAccess) public static let imageFileField = NodeImage.fileField

    /// 超过这个大小的图片先压缩再上传
    @_spi(SiteAccess) public static let imageMaxBytes = NodeImage.maxBytes

    /// 已登录时返回上传密钥
    @_spi(SiteAccess) public static func parseImageKey(_ text: String) -> String? { NodeImage.parseKey(text) }

    /// 图床对一次上传的回答，做成了是插入正文的 Markdown；status 是回复的状态码
    @_spi(SiteAccess) public static func parseImageUpload(status: Int, text: String) throws -> ImageHostReply<String> {
        try NodeImage.parseUpload(status: status, text: text)
    }

    /// 我在图床上传过的全部图片，结果交给 [parseImageList]
    @_spi(SiteAccess) public static let imageListUrl = NodeImage.listUrl

    @_spi(SiteAccess) public static func parseImageList(status: Int, text: String) throws -> ImageHostReply<[HostedImage]> {
        try NodeImage.parseList(status: status, text: text)
    }

    /// 删除图床上的一张图片，回答交给 [parseImageDelete]
    @_spi(SiteAccess) public static func imageDeleteUrl(_ id: String) -> String { NodeImage.deleteUrl(id) }

    @_spi(SiteAccess) public static func parseImageDelete(status: Int, text: String) throws -> ImageHostReply<Void> {
        try NodeImage.parseDelete(status: status, text: text)
    }

    /// 按开头的字节识别图片格式，认不出时为 nil
    @_spi(SiteAccess) public static func imageType(_ head: Data) -> ImageType? { NodeImage.imageType(head) }

    /// 上传一张 type 格式的图片的表单
    @_spi(SiteAccess) public static func imageUploadForm(_ bytes: Data, type: ImageType) -> SiteForm { NodeImage.uploadForm(bytes, type) }

    /// 上传的图片插入正文的写法
    public static func imageSnippet(_ markdown: String) -> String { NodeImage.imageSnippet(markdown) }

    // MARK: 写操作和响应

    /// JSON 内容的类型
    @_spi(SiteAccess) public static let jsonType = Requests.jsonType

    /// 站点网页发写请求时浏览器带上的请求头，app 直接发时照带
    @_spi(SiteAccess) public static let pageHeaders = Requests.pageHeaders

    /// 写请求要带的令牌请求头，tokens 是发请求的账号存着的令牌
    @_spi(SiteAccess) public static func tokenHeaders(_ use: TokenUse, _ tokens: SiteTokens) -> [String: String] { Tokens.headers(use, tokens) }

    /// 收到回复之后要存的令牌，不用换时为 nil；header 按名字读回复头
    @_spi(SiteAccess) public static func renewedTokens(_ use: TokenUse, _ tokens: SiteTokens, header: (String) -> String?) -> SiteTokens? {
        Tokens.renewed(use, tokens, header: header)
    }

    /// 站点网页开始加载时执行的脚本：本地存储里还没有的令牌放进 tokens 里的；tokens 两种都没有时为 nil
    @_spi(SiteAccess) public static func seedPageTokensScript(_ tokens: SiteTokens) -> String? { Tokens.seedScript(tokens) }

    /// 读出站点网页本地存储里两种令牌的脚本，结果交给 `parsePageTokens`
    @_spi(SiteAccess) public static let pageTokensScript = Tokens.readScript

    @_spi(SiteAccess) public static func parsePageTokens(_ json: String) -> SiteTokens { Tokens.parse(json) }

    /// 请求签名的请求头名称
    @_spi(SiteAccess) public static let signHeader = Requests.signHeader

    /// 网页给站点接口请求算的签名，投票和转账要带
    @_spi(SiteAccess) public static func requestSign(method: String, url: String, userAgent: String, body: String) -> String {
        Requests.sign(method: method, url: url, userAgent: userAgent, body: body)
    }

    /// 只看是否成功的写操作，站点拒绝时抛出 [SiteRefusal]
    @_spi(SiteAccess) public static func checkAccepted(_ text: String) throws { try Responses.accepted(text) }

    /// 回复头 cf-mitigated 是 cfMitigated 的回复是不是 Cloudflare 的验证页
    @_spi(SiteAccess) public static func isChallenge(cfMitigated: String?) -> Bool {
        Responses.isChallenge(cfMitigated: cfMitigated)
    }

    /// 不是验证页时，这个状态码表示请求太快、被站点拒绝了
    @_spi(SiteAccess) public static func isRateLimited(status: Int) -> Bool { Responses.isRateLimited(status) }

    /// 不成功的回复里站点说的原因，回复不是这样的 JSON 时为 nil
    @_spi(SiteAccess) public static func refusal(_ text: String) -> SiteRefusal? { Responses.refusal(text) }

    /// url 是站点拦下请求时跳去的禁止扫描提醒页时，返回被拦下的那个地址（提醒页没带时为空），不是时为 nil
    @_spi(SiteAccess) public static func scanBlocked(_ url: String?) -> String? { Responses.scanBlocked(url) }

    /// 站点把请求跳去禁止扫描提醒页时的原话
    public static let scanWarning = Responses.scanWarning
}
