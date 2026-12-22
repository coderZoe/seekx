package com.coderzoe.seekx.core

import java.time.Instant
import java.time.ZoneId

/** 站点规则的入口，按业务分组转给管这块业务的对象，只给数据层用的标了 [SiteAccess] */
object NodeSeek {
    /** 站点的域名 */
    @SiteAccess
    const val HOST = "www.nodeseek.com"

    @SiteAccess
    const val BASE_URL = "https://$HOST"

    /** 按页码取的列表的第一页 */
    const val FIRST_PAGE = 1

    /** 网页的设置页，页面里带着分区和登录信息 */
    @SiteAccess
    val SETTING_PAGE: SiteAddress.Page = SITE_SETTING_PAGE

    // 登录

    @SiteAccess
    const val LOGIN_URL = SignIn.LOGIN_URL
    @SiteAccess
    const val REGISTER_URL = SignIn.REGISTER_URL

    /** 页面脚本：读取登录信息，结果交给 [parseAccount] */
    @SiteAccess
    const val ACCOUNT_SCRIPT = SignIn.ACCOUNT_SCRIPT

    /** 解析页面脚本里 `__config__.user` 的内容，未登录时返回 null */
    @SiteAccess
    fun parseAccount(json: String): MyAccount? = PageConfig.account(json)

    /** 读取页面内嵌的登录信息和分区，页面没有这段数据时返回 null */
    @SiteAccess
    fun parsePageInfo(html: String): PageInfo? = PageConfig.read(html)?.let(PageConfig::pageInfo)

    /** 账号密码登录，captcha 是验证框给的令牌，结果交给 [parsePasswordSignIn] */
    @SiteAccess
    fun passwordSignInRequest(username: String, password: String, captcha: String): SiteRequest = SignIn.passwordRequest(username, password, captcha)

    /** 账号密码登录之后的下一步，没登录成时抛出带站点原话的 [SiteRefusal] */
    @SiteAccess
    fun parsePasswordSignIn(text: String): SignInReply = SignIn.passwordReply(text)

    /** 交两步验证码，结果交给 [parseOtpSignIn] */
    @SiteAccess
    fun otpSignInRequest(code: String, twoFactor: SignInReply.TwoFactor): SiteRequest = SignIn.otpRequest(code, twoFactor)

    /** 交两步验证码之后的下一步，没通过时抛出 [OtpRefusal] */
    @SiteAccess
    fun parseOtpSignIn(text: String): SignInReply = SignIn.otpReply(text)

    /** 用发到邮箱的验证码登录，结果交给 [checkEmailSignedIn] */
    @SiteAccess
    fun emailSignInRequest(email: String, code: String): SiteRequest = SignIn.emailRequest(email, code)

    /** 站点拒绝时抛出带原话的 [SiteRefusal] */
    @SiteAccess
    fun checkEmailSignedIn(text: String) = SignIn.emailSignedIn(text)

    /** 让站点结束这次登录 */
    @SiteAccess
    fun signOutRequest(): SiteRequest = SignIn.signOutRequest()

    /** 短信动态验证：照网页生成这次要发的短信 */
    fun smsChallenge(): SmsChallenge = SignIn.smsChallenge()

    /** 登录前检查用户名和密码填没填；没问题时为 null，有问题时是给用户看的原因 */
    fun credentialsProblem(username: String, password: String): String? = SignIn.credentialsProblem(username, password)

    /** 核对短信前检查手机号，countryCode 不带加号；没问题时为 null，有问题时是给用户看的原因 */
    fun smsPhoneProblem(countryCode: String, number: String): String? = SignIn.smsPhoneProblem(countryCode, number)

    /** 问站点有没有收到 phone 发来的这条短信，结果交给 [parseSmsReceived]；phone 是国家码直接接着号码 */
    @SiteAccess
    fun smsCheckAddress(phone: String, challenge: SmsChallenge): SiteAddress.Api = SignIn.smsCheckAddress(phone, challenge)

    @SiteAccess
    fun parseSmsReceived(text: String): Boolean = SignIn.smsReceived(text)

    /** 站点收到短信以后用 phone 登录，结果交给 [checkSmsSignedIn] */
    @SiteAccess
    fun smsSignInRequest(phone: String, challenge: SmsChallenge): SiteRequest = SignIn.smsSignInRequest(phone, challenge)

    /** 站点拒绝时抛出带原因的 [SiteRefusal] */
    @SiteAccess
    fun checkSmsSignedIn(text: String) = SignIn.smsSignedIn(text)

    /** 站点一直没收到这条短信时网页的说法 */
    const val SMS_NOT_RECEIVED = SignIn.SMS_NOT_RECEIVED

    // 帖子

    /** 帖子列表地址，category 为 null 时是首页 */
    @SiteAccess
    fun listUrl(category: String?, page: Int, sort: Sort): SiteAddress.Page = Posts.listUrl(category, page, sort)

    /** 推荐阅读（站点的精品帖）列表地址，和首页的列表一个样子 */
    @SiteAccess
    fun awardUrl(page: Int, sort: Sort): SiteAddress.Page = Posts.awardUrl(page, sort)

    /** 搜索地址，category 为 null 时搜全部分区。只有登录后可用，未登录时站点会跳转到 Google；和找人共用 [SEARCH_INTERVAL_MS] 的限速 */
    @SiteAccess
    fun searchUrl(query: String, category: String?, page: Int): SiteAddress.Page = Posts.searchUrl(query, category, page)

    /** 搜帖子能选的分区，和网页搜索框里的一样 */
    fun searchCategories(all: List<Category>): List<Category> = Posts.searchCategories(all)

    @SiteAccess
    fun postUrl(postId: Long, page: Int): SiteAddress.Page = Posts.pageUrl(postId, page)

    /** 帖子的网页地址，分享或用浏览器打开时用 */
    fun postShareUrl(postId: Long): String = Posts.pageUrl(postId, 1).url

    @SiteAccess
    fun parsePostList(html: String, page: Int): PostListPage = PostListParser.parse(html, page)

    /** 解析帖子页，页面没有帖子数据时返回 null */
    @SiteAccess
    fun parsePost(html: String): PostPage? = PostPageParser.parse(html)

    /** 楼层所在的页 */
    fun pageOfFloor(floor: Int): Int = Posts.pageOfFloor(floor)

    /** 这一页最后一层的楼层号 */
    fun lastFloorOfPage(page: Int): Int = Posts.lastFloorOfPage(page)

    /** 正文里的链接指向哪里 */
    fun siteLink(url: String): SiteLink = SiteLinks.of(url)

    /** 由已加载的楼层算出每层收到的回复 */
    fun replies(comments: List<Comment>): Map<Int, List<ReplyEntry>> = collectReplies(comments)

    /** 这个分区的帖子要不要查楼主的等级，看提不提醒交易风险；category 是分区的代号 */
    fun checksOpLevel(category: String?): Boolean = PostRisk.checks(category)

    /** 楼主是 opLevel 级时一楼正文下面的交易风险提醒，网页上的原文；不用提醒时为 null */
    fun postRiskAlert(category: String?, opLevel: Int): String? = PostRisk.alert(category, opLevel)

    /** 隐藏高权限帖：帖子要求的阅读等级比 level 高，没登录时 level 是 0 */
    fun aboveLevel(limit: ReadLimit?, level: Int): Boolean = ReadLimit.above(limit, level)

    // 评论

    @SiteAccess
    fun newCommentRequest(postId: Long, content: String): SiteRequest = ContentApi.newRequest(postId, content)

    @SiteAccess
    fun editCommentRequest(commentId: Long, content: String): SiteRequest = ContentApi.editRequest(commentId, content)

    /** 编辑主楼，站点要求同时带上标题和阅读权限 */
    @SiteAccess
    fun editPostRequest(postId: Long, title: String, readLimit: ReadLimit?, content: String): SiteRequest =
        ContentApi.editPostRequest(postId, title, readLimit, content)

    @SiteAccess
    fun parseSubmit(text: String): SubmitResult = ContentApi.submitted(text)

    /** 给草稿追加"回复"按钮生成的标记（回复 name 在第 floor 层的话），草稿已经以这个标记结尾时不重复 */
    fun withReply(draft: String, postId: Long, floor: Int, name: String): String = Draft.withReply(draft, postId, floor, name)

    /** 给草稿追加"引用"按钮生成的内容，这一层要有作者名字 */
    fun withQuote(draft: String, postId: Long, comment: Comment, zone: ZoneId = ZoneId.systemDefault()): String =
        Draft.withQuote(draft, postId, comment, zone)

    /** 草稿里"回复""引用"按钮写进去、指向帖子 postId 的回复标记和引用块，编辑框把它们显示成标签和卡片；不在帖子里（postId 为 null）时没有 */
    fun draftMarks(draft: String, postId: Long?): List<DraftMark> = if (postId == null) emptyList() else Draft.marks(draft, postId)

    // 发新帖

    /** 网页的发帖页，页面里带着分区和登录信息 */
    @SiteAccess
    val NEW_POST_PAGE: SiteAddress.Page = Posting.PAGE

    /** 发新帖的请求，category 是分区的代号 */
    @SiteAccess
    fun newPostRequest(title: String, category: String, readLimit: ReadLimit?, content: String): SiteRequest =
        ContentApi.newPostRequest(title, category, readLimit, content)

    /** 发新帖成功后新帖的 id，认不出时为 null；站点拒绝时抛出 SiteRefusal */
    @SiteAccess
    fun parseNewPost(text: String): Long? = ContentApi.published(text)

    /** 点发布时照网页检查，有问题时是网页的提示原话，没问题时为 null */
    fun newPostProblem(title: String, category: Category?): String? = Posting.problem(title, category)

    /** 发到这个板块要先确认的扣费说明（网页原话），不用确认时为 null */
    fun newPostFee(category: Category): String? = Posting.fee(category)

    /** 编辑主楼点发送时照网页检查，有问题时是网页的提示原话，没问题时为 null */
    fun editPostProblem(title: String): String? = Posting.editProblem(title)

    /** 编辑主楼时阅读限制从 before 改成 after 要先确认的扣费说明（网页原话），不用确认时为 null */
    fun editPostFee(before: ReadLimit?, after: ReadLimit?): String? = Posting.editFee(before, after)

    /** 发帖能选的板块 */
    fun postingCategories(all: List<Category>): List<Category> = Posting.categories(all)

    /** 等级是 myLevel 时能选的阅读限制，null 是公开 */
    fun readLimitChoices(myLevel: Int): List<ReadLimit?> = Posting.readLimits(myLevel)

    /** 阅读限制在网页发帖页上的写法：公开、Lv1、私有 */
    fun readLimitText(limit: ReadLimit?): String = Posting.readLimitText(limit)

    /** 发帖页下面的"重要提醒"，网页原文 */
    val postingNotice: PostingNotice get() = Posting.NOTICE

    // 表态和收藏

    @SiteAccess
    fun reactionRequest(commentId: Long, reaction: Reaction): SiteRequest = Reactions.request(commentId, reaction)

    @SiteAccess
    fun parseReaction(text: String): ReactionResult = Reactions.result(text)

    /** 已经对这层表过这个态时网页提示的话，没表过时为 null */
    fun alreadyReacted(comment: Comment, reaction: Reaction): String? = Reactions.already(comment, reaction)

    /** 投喂鸡腿前问的话，看今天还有没有免费的 */
    fun likeQuestion(freeLikes: FreeLikes): String = Reactions.likeQuestion(freeLikes)

    /** 反对前问的话 */
    fun dislikeQuestion(): String = Reactions.dislikeQuestion()

    /** 自己的收藏，站点只给登录的账号自己看 */
    @SiteAccess
    fun collectionsUrl(page: Int): SiteAddress.Api = Collections.listUrl(page)

    @SiteAccess
    fun parseCollections(text: String, page: Int): Page<MemberPost, Int> = Collections.posts(text, page)

    @SiteAccess
    fun collectRequest(postId: Long, collected: Boolean): SiteRequest = Collections.request(postId, collected)

    @SiteAccess
    fun parseCollect(text: String): CollectResult = Collections.result(text)

    // 投票

    /** 投票的内容和票数 */
    @SiteAccess
    fun voteUrl(id: Long): SiteAddress.Api = Votes.infoUrl(id)

    @SiteAccess
    fun parseVote(text: String): VoteInfo = Votes.parseInfo(text)

    /** 创建投票，站点要求至少一个选项，标题和选项都不能为空 */
    @SiteAccess
    fun createVoteRequest(title: String, multiple: Boolean, isPublic: Boolean, options: List<String>): SiteRequest =
        Votes.createRequest(title, multiple, isPublic, options)

    @SiteAccess
    fun parseCreatedVote(text: String): Long = Votes.parseCreated(text)

    @SiteAccess
    fun castVoteRequest(optionIds: List<Long>): SiteRequest = Votes.castRequest(optionIds)

    /** 投票插入正文的写法 */
    fun voteSnippet(id: Long): String = Votes.snippet(id)

    /** 投票的链接（nsapp://vote?id=编号），正文里就是这样写的 */
    fun voteLink(id: Long): String = Votes.link(id)

    /** 生成投票前照网页的检查，没问题时为 null，有问题时是网页的原话 */
    fun voteProblem(title: String, options: List<String>): String? = Votes.problem(title, options)

    /** 创建投票前网页弹出的确认 */
    val voteConfirm: Confirmation get() = Votes.CREATE_CONFIRM

    // 抽奖

    /** 抽奖生成页点"生成链接"时照网页的检查，post、count、start 是填的字，没问题时为 null，有问题时是网页的原话 */
    fun lotteryProblem(post: String, count: String, start: String): String? = Lottery.problem(post, count, start)

    /** 生成页填的字过了检查时的这次抽奖，revealTime 是开奖时间的毫秒数，removeDuplicated 是"楼层去重"；没填好时为 null，原因见 [lotteryProblem] */
    fun lotteryDraw(post: String, revealTime: Long, count: String, start: String, removeDuplicated: Boolean): LotteryDraw? =
        Lottery.draw(post, revealTime, count, start, removeDuplicated)

    /** 开奖链接，网页"复制"复制的就是它 */
    fun lotteryLink(draw: LotteryDraw): String = Lottery.link(draw)

    /** 开奖链接的 markdown 写法 `[开奖链接](链接)`，插进正文的和网页"复制为markdown"复制的都是它 */
    fun lotterySnippet(draw: LotteryDraw): String = Lottery.snippet(draw)

    /** 开奖页打开时，没到开奖时间网页写的话 */
    const val LOTTERY_WAITING = "未到开奖时间"

    /** 到没到开奖时间，now 是现在的毫秒数 */
    fun lotteryRevealed(draw: LotteryDraw, now: Long = System.currentTimeMillis()): Boolean = Lottery.revealed(draw, now)

    /** 开奖时刻帖子的楼层名单，结果交给 [parseLotteryFloors] */
    @SiteAccess
    fun lotteryFloorsUrl(draw: LotteryDraw): SiteAddress.Api = Lottery.floorsUrl(draw)

    @SiteAccess
    fun parseLotteryFloors(text: String): List<LotteryFloor> = Lottery.floors(text)

    /** 开奖用的公开随机数（drand，站点以外的地址），结果交给 [parseLotteryRandomness] */
    @SiteAccess
    fun lotteryRandomnessUrl(draw: LotteryDraw): String = Lottery.randomnessUrl(draw)

    @SiteAccess
    fun parseLotteryRandomness(text: String): String = Lottery.randomness(text)

    /** 用楼层名单和随机数算出中奖名单，和网页一样 */
    fun drawLottery(draw: LotteryDraw, floors: List<LotteryFloor>, randomness: String): List<LotteryEntry> = Lottery.draw(draw, floors, randomness)

    /** 名单上方那句：中了、没中，还是没登录，me 为 null 是没登录 */
    fun lotteryOutcome(entries: List<LotteryEntry>, me: Long?): LotteryOutcome = Lottery.outcome(entries, me)

    /** 开奖时间（毫秒）按手机的时区写成网页的样子（年-月-日 时:分:秒） */
    fun lotteryTimeText(revealTime: Long): String = Lottery.timeText(revealTime, ZoneId.systemDefault())

    /** 网页"生成@消息"拼出的那段文字，有中奖的人不知道名字时为 null */
    fun lotteryAtMessage(postId: Long, entries: List<LotteryEntry>): String? = Lottery.atMessage(postId, entries)

    // 消息

    /** 系统通知是这个账号发来的私信 */
    const val SYSTEM_UID = Inbox.SYSTEM_UID

    /** 未读数 */
    @SiteAccess
    val UNREAD_URL: SiteAddress.Api = Inbox.UNREAD_URL

    /** 别人在我的帖子下的评论，网页叫"回复主题" */
    @SiteAccess
    val REPLY_LIST_URL: SiteAddress.Api = Inbox.REPLY_LIST_URL

    /** 正文标记了我的评论，"回复"和"引用"按钮都算 */
    @SiteAccess
    val MENTION_LIST_URL: SiteAddress.Api = Inbox.MENTION_LIST_URL

    /** 私信对话列表 */
    @SiteAccess
    val CONVERSATION_LIST_URL: SiteAddress.Api = Inbox.CONVERSATION_LIST_URL

    /** 和某人的私信内容，uid 为 [SYSTEM_UID] 时是系统通知 */
    @SiteAccess
    fun chatUrl(uid: Long): SiteAddress.Api = Inbox.chatUrl(uid)

    /** 签名里常见的私信链接：说明是"私信"，地址是网页上和 uid 私信的页面，别人点了就打开和他的私信 */
    fun chatLinkMarkdown(uid: Long): String = "[私信](${Inbox.chatPage(uid)})"

    @SiteAccess
    fun parseUnread(text: String): UnreadCounts = Inbox.unread(text)

    @SiteAccess
    fun parseConversations(text: String, myUid: Long): List<Conversation> = Inbox.conversations(text, myUid)

    @SiteAccess
    fun parseSystemNotices(text: String): List<SystemNotice> = SystemNotices.parse(text)

    /** 合并"回复主题"和"@我"，同一条评论在两个列表里都有时合成一条，按时间从新到旧 */
    @SiteAccess
    fun parseCommentNotices(replies: String, mentions: String): List<CommentNotice> = Inbox.commentNotices(replies, mentions)

    @SiteAccess
    fun parseChat(text: String): Chat = Inbox.chat(text)

    /** 一条私信显示的内容，和站点取回来时的显示规则一致 */
    fun messageBlocks(text: String, markdown: Boolean): List<Block> = Inbox.blocks(text, markdown)

    /** 评论和我的关系。还没取到评论内容时只能从所在列表判断 */
    @SiteAccess
    fun relation(notice: CommentNotice, snippet: FloorSnippet?, myName: String?): CommentRelation = Inbox.relation(notice, snippet, myName)

    /** 评论回复或引用了我的那一层，通知里要显示我的原话；指向主楼或者没有时为 null */
    fun originalFloor(snippet: FloorSnippet?, myName: String?): Int? = Inbox.originalFloor(snippet, myName)

    /** 通知里要显示的楼层内容 */
    @SiteAccess
    fun snippet(comment: Comment, title: String): FloorSnippet = Snippets.of(comment, title)

    @SiteAccess
    fun markRepliesViewed(ids: List<Long>): SiteRequest = Inbox.markRepliesViewed(ids)

    @SiteAccess
    fun markMentionsViewed(ids: List<Long>): SiteRequest = Inbox.markMentionsViewed(ids)

    @SiteAccess
    fun markFloorRepliesViewed(commentIds: List<Long>): SiteRequest = Inbox.markFloorRepliesViewed(commentIds)

    @SiteAccess
    fun markMessagesViewed(ids: List<Long>): SiteRequest = Inbox.markMessagesViewed(ids)

    @SiteAccess
    fun sendMessageRequest(receiverUid: Long, content: String, markdown: Boolean): SiteRequest =
        Inbox.sendRequest(receiverUid, content, markdown)

    // 用户

    fun avatarUrl(uid: Long): String = Members.avatarUrl(uid)

    /** 是不是用户头像的地址：头像地址不变、图会换，要照站点给的有效期存 */
    fun isAvatarUrl(url: String): Boolean = Members.isAvatarUrl(url)

    /** 是不是站点的头像或表情：各处反复用到的小图，和帖子里的照片分开存 */
    fun isAvatarOrStickerUrl(url: String): Boolean = Members.isAvatarUrl(url) || Stickers.isStickerUrl(url)

    /** 网页上 @名字 链到的地址，名字完全一样的用户存在时跳转到这个人的主页，不存在时 404 */
    @SiteAccess
    fun memberByNameUrl(name: String): SiteAddress.Page = Members.byNameUrl(name)

    /** 用户主页的网页地址，分享时用 */
    fun memberShareUrl(uid: Long): String = Members.spaceUrl(uid).url

    /** 用户信息，带上个人说明页 */
    @SiteAccess
    fun memberUrl(uid: Long): SiteAddress.Api = Members.infoUrl(uid)

    /** 只查一个人的等级的地址 */
    @SiteAccess
    fun memberLevelUrl(uid: Long): SiteAddress.Api = Members.levelUrl(uid)

    /** 用户的主题帖和评论，一页一页往后取，取到空的一页就是没有了 */
    @SiteAccess
    fun memberPostsUrl(uid: Long, page: Int): SiteAddress.Api = Members.postsUrl(uid, page)

    @SiteAccess
    fun memberCommentsUrl(uid: Long, page: Int): SiteAddress.Api = Members.commentsUrl(uid, page)

    /** 我关注的人和关注我的人，一次给出全部 */
    @SiteAccess
    val FOLLOWING_URL: SiteAddress.Api = Members.FOLLOWING_URL
    @SiteAccess
    val FOLLOWERS_URL: SiteAddress.Api = Members.FOLLOWERS_URL

    /** 按名字找人，名字里包含这段文字就算，不分大小写。要登录，和搜帖子共用 [SEARCH_INTERVAL_MS] 的限速 */
    @SiteAccess
    fun findMembersUrl(name: String): SiteAddress.Api = Members.findUrl(name)

    /** 站点的找人和搜帖子共用一个限速：两次之间至少隔这么久，太快时返回 429 和"每隔2秒可以操作一次"（2026-11-17 实测，找人后 0.5 秒搜帖子被拒） */
    const val SEARCH_INTERVAL_MS = 2_000L

    @SiteAccess
    fun parseMember(text: String): Member = Members.member(text)

    @SiteAccess
    fun parseMemberLevel(text: String): Int = Members.level(text)

    /** 按名字找人的结果、我关注的人和关注我的人 */
    @SiteAccess
    fun parseMemberList(text: String): List<MemberSummary> = Members.list(text)

    @SiteAccess
    fun parseMemberPosts(text: String, page: Int): Page<MemberPost, Int> = Members.posts(text, page)

    @SiteAccess
    fun parseMemberComments(text: String, page: Int): Page<MemberComment, Int> = Members.comments(text, page)

    @SiteAccess
    fun followRequest(uid: Long, followed: Boolean): SiteRequest = Members.followRequest(uid, followed)

    /** level 级、有 coin 个鸡腿时的等级进度，和网页的进度页一致 */
    fun levelProgress(level: Int, coin: Int): LevelProgress = Levels.progress(level, coin)

    // 我的资料

    /** 我的 Bio、签名、Readme */
    @SiteAccess
    fun introductionUrl(uid: Long): SiteAddress.Api = Introductions.url(uid)

    @SiteAccess
    fun parseIntroduction(text: String): Introduction = Introductions.parse(text)

    /** 三项一起交，和网页设置页一样 */
    @SiteAccess
    fun introductionRequest(introduction: Introduction): SiteRequest = Introductions.request(introduction)

    /** 站点拒绝时抛出 [SiteRefusal]，站点没说原因时用网页的"更新失败" */
    @SiteAccess
    fun checkIntroductionSaved(text: String) = Introductions.saved(text)

    /** 存好后网页的提示 */
    const val INTRODUCTION_SAVED = Introductions.SAVED

    /** 交之前照网页检查签名，有问题时是网页的提示原话，没问题时为 null */
    fun signatureProblem(signature: String): String? = Introductions.signatureProblem(signature)

    /** 签名在帖子里的样子：Markdown 转成的一段文字，和楼层下面的签名一样拍平成一段 */
    fun signatureInlines(markdown: String): List<Inline> = Markdown.blocks(markdown).flatInlines()

    /** 内容的纯文字，给只能放文字的地方用（比如手机的系统通知）：表情写成短代码，图片、投票写成 [图片]、[投票] */
    fun plainText(blocks: List<Block>): String = blocks.plainText()

    /** 通知里楼层内容的纯文字，写法同上 */
    fun plainText(snippet: FloorSnippet): String = snippet.inlines.plainText()

    /** 头像裁成的边长 */
    const val AVATAR_SIZE = Avatars.SIZE

    /** 选的文件能不能当头像，type 是文件类型，bytes 是文件大小；有问题时是网页的提示原话 */
    fun avatarFileProblem(type: String?, bytes: Long): String? = Avatars.fileProblem(type, bytes)

    /** 原图的像素够不够裁头像，不够时是网页的提示原话 */
    fun avatarSizeProblem(width: Int, height: Int): String? = Avatars.sizeProblem(width, height)

    /** 头像传好后网页的提示 */
    const val AVATAR_UPLOADED = Avatars.UPLOADED_TEXT

    /** 上传裁好的头像，png 是 [AVATAR_SIZE] 见方的 PNG */
    @SiteAccess
    fun avatarRequest(png: ByteArray): SiteRequest = Avatars.request(png)

    /** 按上传的状态码判断成没成，没成时抛出带网页原话的 [SiteRefusal] */
    @SiteAccess
    fun checkAvatarUploaded(status: Int) = Avatars.uploaded(status)

    // 账号与安全

    /** 设置页（[SETTING_PAGE]）内嵌的登录信息里的联系方式：绑定的邮箱、绑没绑 Telegram；读不出登录信息时抛出 [UnreadableReply] */
    @SiteAccess
    fun parseContact(html: String): SettingContact = AccountSecurity.contact(PageConfig.read(html) ?: throw UnreadableReply())

    // Telegram 提醒

    /** 绑定 Telegram 时登录组件要的机器人编号 */
    @SiteAccess
    val TELEGRAM_BOT_URL: SiteAddress.Api = TelegramLink.BOT_ID_URL

    @SiteAccess
    fun parseTelegramBot(text: String): String = TelegramLink.botId(text)

    /** 绑定的 Telegram 账号的名字和头像 */
    @SiteAccess
    val TELEGRAM_ACCOUNT_URL: SiteAddress.Api = TelegramLink.ACCOUNT_URL

    @SiteAccess
    fun parseTelegramName(text: String): String = TelegramLink.name(text)

    /** 在站点网页里取 Telegram 授权的脚本，见 [TelegramLink.authScript] */
    @SiteAccess
    fun telegramAuthScript(bridge: String, botId: String): String = TelegramLink.authScript(bridge, botId)

    @SiteAccess
    fun telegramBindRequest(authData: String): SiteRequest = TelegramLink.bindRequest(authData)

    @SiteAccess
    fun checkTelegramBound(text: String) = TelegramLink.bindAccepted(text)

    @SiteAccess
    fun telegramUnbindRequest(): SiteRequest = TelegramLink.unbindRequest()

    @SiteAccess
    fun checkTelegramUnbound(text: String) = TelegramLink.unbindAccepted(text)

    /** 网页的提示：绑定成功、解绑成功、绑定失败 */
    const val TELEGRAM_BOUND = TelegramLink.BOUND
    const val TELEGRAM_UNBOUND = TelegramLink.UNBOUND
    const val TELEGRAM_BIND_FAILED = TelegramLink.BIND_FAILED

    /** 新密码的要求，网页的原话 */
    const val PASSWORD_HINT = AccountSecurity.PASSWORD_HINT

    /** 改好后网页的提示 */
    const val PASSWORD_CHANGED = AccountSecurity.PASSWORD_CHANGED

    /** 用原密码改之前照网页检查，有问题时是给用户看的原因，没问题时为 null */
    fun passwordProblem(oldPassword: String, password: String, again: String): PasswordProblem? =
        AccountSecurity.passwordProblem(oldPassword, password, again)

    /** 用邮箱验证码改之前照网页检查，有问题时是给用户看的原因，没问题时为 null */
    fun passwordByEmailProblem(code: String, password: String, again: String): PasswordProblem? =
        AccountSecurity.passwordByEmailProblem(code, password, again)

    @SiteAccess
    fun passwordRequest(oldPassword: String, password: String): SiteRequest = AccountSecurity.passwordRequest(oldPassword, password)

    @SiteAccess
    fun passwordByEmailRequest(code: String, password: String): SiteRequest = AccountSecurity.passwordByEmailRequest(code, password)

    /** 站点拒绝时抛出带原因的 [SiteRefusal] */
    @SiteAccess
    fun checkPasswordChanged(text: String) = AccountSecurity.passwordChanged(text)

    /** 让站点把验证码发到 email，token 是这一次人机验证给的 */
    @SiteAccess
    fun emailCodeRequest(email: String, use: EmailCodeUse, token: String): SiteRequest = AccountSecurity.emailCodeRequest(email, use, token)

    /** 站点拒绝时抛出带原因的 [SiteRefusal] */
    @SiteAccess
    fun checkEmailCodeSent(text: String) = AccountSecurity.emailCodeSent(text)

    /** 站点表单里验证框（Cloudflare Turnstile）的 sitekey，只在 nodeseek.com 的页面上能用 */
    @SiteAccess
    const val HUMAN_CHECK_SITE_KEY = HumanCheck.SITE_KEY

    /** 站点加载验证框的脚本 */
    @SiteAccess
    const val HUMAN_CHECK_SCRIPT = HumanCheck.SCRIPT

    /** 验证码发出去之后网页的提示 */
    const val EMAIL_CODE_SENT = AccountSecurity.EMAIL_CODE_SENT

    /** 发过一次验证码，要隔这么多秒才能再发，和网页一样 */
    const val EMAIL_CODE_INTERVAL_SECONDS = AccountSecurity.EMAIL_CODE_INTERVAL_SECONDS

    /** 改邮箱成功后网页的提示 */
    const val EMAIL_CHANGED = AccountSecurity.EMAIL_CHANGED

    /** 发验证码前照网页检查邮箱，没问题时为 null，有问题时是网页的原话 */
    fun emailAddressProblem(email: String): String? = AccountSecurity.emailAddressProblem(email)

    /** 改邮箱之前照网页检查，没问题时为 null */
    fun emailProblem(code: String, password: String): EmailProblem? = AccountSecurity.emailProblem(code, password)

    /** 换绑定的邮箱，code 是发到新邮箱的验证码，结果交给 [checkEmailChanged] */
    @SiteAccess
    fun emailRequest(email: String, code: String, password: String): SiteRequest = AccountSecurity.emailRequest(email, code, password)

    @SiteAccess
    fun checkEmailChanged(text: String) = AccountSecurity.emailChanged(text)

    /** 两步验证开没开 */
    @SiteAccess
    val OTP_STATUS_URL: SiteAddress.Api = AccountSecurity.OTP_STATUS_URL

    /** 站点没说开没开时抛出 [SiteRefusal] */
    @SiteAccess
    fun parseOtpEnabled(text: String): Boolean = AccountSecurity.otpEnabled(text)

    /** 最近登录的地址和时间，结果交给 [parseSignInHistory] */
    @SiteAccess
    val SIGN_IN_HISTORY_URL: SiteAddress.Api = AccountSecurity.SIGN_IN_HISTORY_URL

    @SiteAccess
    fun parseSignInHistory(text: String): List<SignInRecord> = AccountSecurity.signInHistory(text)

    /** 启用、关闭两步验证之前照网页检查账户密码，有问题时是给用户看的原因，没问题时为 null */
    fun otpPasswordProblem(password: String): String? = AccountSecurity.otpPasswordProblem(password)

    /** 启用（enable 为 true）或关闭两步验证 */
    @SiteAccess
    fun otpRequest(enable: Boolean, password: String): SiteRequest = AccountSecurity.otpRequest(enable, password)

    /** 启用成功时站点给的密钥和 otpauth 链接，站点拒绝时抛出带原因的 [SiteRefusal] */
    @SiteAccess
    fun parseOtpCreated(text: String): OtpSecret = AccountSecurity.otpCreated(text)

    /** 站点拒绝时抛出带原因的 [SiteRefusal] */
    @SiteAccess
    fun checkOtpRemoved(text: String) = AccountSecurity.otpRemoved(text)

    // 屏蔽

    /** 我的屏蔽名单 */
    @SiteAccess
    val BLOCK_LIST_URL: SiteAddress.Api = Blocks.LIST_URL

    @SiteAccess
    fun parseBlockList(text: String): List<SiteUser> = Blocks.list(text)

    /** 按名字屏蔽一个人，和网页设置里的"添加屏蔽"一样 */
    @SiteAccess
    fun blockRequest(name: String): SiteRequest = Blocks.addRequest(name)

    @SiteAccess
    fun unblockRequest(uid: Long): SiteRequest = Blocks.removeRequest(uid)

    // 自定义首页版块

    /** 我在自定义首页版块里选过的 */
    @SiteAccess
    val HOME_SECTIONS_URL: SiteAddress.Api = HomeSections.URL

    /** 能选的分区和现在显不显示，categories 是站点页面带的分区 */
    @SiteAccess
    fun parseHomeSections(text: String, categories: List<Category>): List<HomeSection> = HomeSections.sections(text, categories)

    /** 让一个分区在首页"全部"里显示或不显示，和网页设置里拨一下开关一样 */
    @SiteAccess
    fun homeSectionRequest(category: String, shown: Boolean): SiteRequest = HomeSections.request(category, shown)

    /** 站点拒绝时抛出 [SiteRefusal]，站点没说原因时用网页的"更新服务器端配置失败" */
    @SiteAccess
    fun checkHomeSectionSaved(text: String) = HomeSections.saved(text)

    // 合作商家和友站链接

    /** 网页的合作商家页，结果交给 [parseProviders] */
    @SiteAccess
    val PROVIDERS_PAGE: SiteAddress.Page = Partners.PROVIDERS_PAGE

    @SiteAccess
    fun parseProviders(html: String): ProvidersPage = Partners.providers(html)

    /** 网页的友站链接页，结果交给 [parseFriends] */
    @SiteAccess
    val FRIENDS_PAGE: SiteAddress.Page = Partners.FRIENDS_PAGE

    @SiteAccess
    fun parseFriends(html: String): FriendsPage = Partners.friends(html)

    // 关于本站

    /** 站点对自己的介绍和官方的联系方式 */
    val INTRO: SiteIntro = SiteIntro

    // 管理记录

    /** 站点的管理记录，page 从 1 开始，要登录 */
    @SiteAccess
    fun rulingsUrl(page: Int): SiteAddress.Api = Rulings.url(page)

    /** 动作里的版块名从 categories 里找，找不到时写站点给的版块代号 */
    @SiteAccess
    fun parseRulings(text: String, page: Int, categories: List<Category>): Page<Ruling, Int> = Rulings.page(text, page, categories)

    /** 管理记录的时间，照网页写成 zone 时区的"2026/11/14 11:40:00" */
    fun rulingTimeText(time: Instant, zone: ZoneId): String = SiteTime.text(time, zone)

    // 鸡腿和星辰

    /** 我的鸡腿流水，page 从 1 开始 */
    @SiteAccess
    fun coinRecordsUrl(page: Int): SiteAddress.Api = Ledgers.coinsUrl(page)

    @SiteAccess
    fun parseCoinRecords(text: String, page: Int): Page<CoinRecord, Int> = Ledgers.coins(text, page)

    /** uid 的星辰流水，before 是上一页给的游标，第一页为 null */
    @SiteAccess
    fun stardustRecordsUrl(uid: Long, before: Long?): SiteAddress.Api = Ledgers.stardustUrl(uid, before)

    @SiteAccess
    fun parseStardustRecords(text: String): Page<StardustRecord, Long> = Ledgers.stardust(text)

    /** 转账前向站点确认收款人 */
    @SiteAccess
    fun transferPrepareRequest(uid: Long): SiteRequest = Stardust.prepareRequest(uid)

    /** 站点确认的收款人名字，转账确认框里用它 */
    @SiteAccess
    fun parseTransferReceiver(text: String): String = Stardust.receiver(text)

    /** 给 uid 转 amount 星辰，转出后不可退回，回复交给 [checkTransferred] */
    @SiteAccess
    fun transferRequest(uid: Long, amount: Int): SiteRequest = Stardust.sendRequest(uid, amount)

    @SiteAccess
    fun checkTransferred(text: String) = Stardust.checkSent(text)

    // 收款码

    /** 收款码插入正文的写法，memberId 是收款人，也就是生成它的我；refId、amount 是生成页填的字，不是正文里认得出的数字时为 null */
    @SiteAccess
    fun receiveSnippet(memberId: Long, refId: String, description: String, amount: String, onetime: Boolean): String? =
        ReceiveCodes.snippet(memberId, refId, description, amount, onetime)

    /** 生成收款码时 Ref ID 的默认值，和网页一样是随机的 */
    fun newReceiveRefId(): Long = ReceiveCodes.newRefId()

    /** 生成收款码时备注的默认值 */
    const val DEFAULT_RECEIVE_DESCRIPTION = ReceiveCodes.DEFAULT_DESCRIPTION

    /** 收款码收到的所有付款，结果交给 [parseReceivedPayments] */
    @SiteAccess
    fun receivePaymentsUrl(code: ReceiveCode): SiteAddress.Api = ReceiveCodes.paymentsUrl(code)

    /** 付款记录的条数和收到的星辰 */
    @SiteAccess
    fun parseReceivedPayments(text: String): ReceivedPayments = ReceiveCodes.received(text)

    /** 收款码里 me 付的记录，结果交给 [parseReceivePaid] */
    @SiteAccess
    fun myReceivePaymentsUrl(code: ReceiveCode, me: Long): SiteAddress.Api = ReceiveCodes.myPaymentsUrl(code, me)

    @SiteAccess
    fun parseReceivePaid(text: String): Boolean = ReceiveCodes.paid(text)

    /** 按收款码付款前向站点确认收款人，结果交给 [parsePaymentReceiver] */
    @SiteAccess
    fun paymentPrepareRequest(code: ReceiveCode): SiteRequest = Stardust.prepareRequest(code.memberId)

    /** 站点确认的收款人名字，付款面板里用它 */
    @SiteAccess
    fun parsePaymentReceiver(text: String): String? = Stardust.paymentReceiver(text)

    /** 按收款码付款，转出后不可退回，回复交给 [checkPaid] */
    @SiteAccess
    fun payRequest(code: ReceiveCode): SiteRequest = Stardust.payRequest(code)

    @SiteAccess
    fun checkPaid(text: String) = Stardust.checkPaid(text)

    // 签到

    /** 今天的进度要读两份：今日进度和签到排行榜第 1 页 */
    @SiteAccess
    val TODAY_PROGRESS_URL: SiteAddress.Api = Attendance.PROGRESS_URL

    @SiteAccess
    fun parseTodayProgress(progress: String, board: CheckInBoard): TodayProgress = Attendance.today(progress, board)

    /** 投喂鸡腿前查今天的免费次数 */
    @SiteAccess
    val FREE_LIKE_URL: SiteAddress.Api = Attendance.FREE_LIKE_URL

    @SiteAccess
    fun parseFreeLikes(text: String): FreeLikes = Attendance.freeLikes(text)

    /** 签到 */
    @SiteAccess
    fun checkInRequest(kind: CheckInKind): SiteRequest = Attendance.checkInRequest(kind)

    @SiteAccess
    fun parseCheckIn(text: String): CheckInResult = Attendance.checkIn(text)

    /** 今天签到排行榜的第 page 页（从 1 起） */
    @SiteAccess
    fun checkInBoardUrl(page: Int): SiteAddress.Api = Attendance.boardUrl(page)

    @SiteAccess
    fun parseCheckInBoard(text: String, page: Int): CheckInBoard = Attendance.board(text, page)

    /** 网页排行榜页上的字：签过时的那句、没签时的那句、排行榜的标题、两个按钮 */
    fun checkInSignedText(gain: Int, order: Int): String = Attendance.signedText(gain, order)
    const val CHECK_IN_UNSIGNED = Attendance.UNSIGNED
    const val CHECK_IN_BOARD_TITLE = Attendance.BOARD_TITLE
    fun checkInKindText(kind: CheckInKind): String = Attendance.kindText(kind)

    // 邀请码

    /** 我的邀请码，page 从 1 开始 */
    @SiteAccess
    fun inviteCodesUrl(page: Int): SiteAddress.Api = Invites.listUrl(page)

    @SiteAccess
    fun parseInviteCodes(text: String, page: Int): Page<InviteCode, Int> = Invites.list(text, page)

    /** 现在能用什么买邀请码、各要多少 */
    @SiteAccess
    val INVITE_PRICES_URL: SiteAddress.Api = Invites.PRICES_URL

    @SiteAccess
    fun parseInvitePrices(text: String): Map<InvitePayment, Int> = Invites.prices(text)

    @SiteAccess
    fun buyInviteRequest(payment: InvitePayment): SiteRequest = Invites.buyRequest(payment)

    /** 买邀请码的回复，返回买完剩下的鸡腿或星辰 */
    @SiteAccess
    fun parseInviteBought(text: String, payment: InvitePayment): Int? = Invites.bought(text, payment)

    // 编辑器

    /** 编辑器里能选的表情 */
    val stickerGroups: List<StickerGroup> get() = Stickers.pickable

    /** 工具栏按钮改写后的文字和选中范围 */
    fun format(text: EditorText, format: Format): EditorText = Formatting.apply(text, format)

    /** 插入一个提示块，写法见 [Formatting.alert] */
    fun alert(text: EditorText, kind: AlertKind, fold: AlertFold): EditorText = Formatting.alert(text, kind, fold)

    /** 在光标处插入一段内容，替换选中的文字 */
    fun insert(text: EditorText, snippet: String): EditorText = Formatting.insert(text, snippet)

    /** 表情插入正文的写法，两边留空格，和网页一致 */
    fun stickerSnippet(sticker: EditorSticker): String = Stickers.snippet(sticker)

    /** 发帖、回帖时预览的内容，按站点帖子的 Markdown 规则显示，提示块、折叠块、标签页和发出去以后一样；postId 是写在哪个帖子里，引用它某一层的显示成楼层引用，回复它某一层的标记和编辑框里一样显示成回复标签，发新帖时为 null */
    fun previewBlocks(markdown: String, postId: Long?): List<Block> = Markdown.postBlocks(markdown, postId).map(::markReplies)

    /** 用户主页的说明，和网页一样用不带插件的 Markdown 规则，提示块这些写法照原样显示 */
    fun readmeBlocks(markdown: String): List<Block> = Markdown.blocks(markdown)

    // 图床

    /** 向 NodeSeek 要一份给 NodeImage 的授权，结果交给 [parseImageGrant] */
    @SiteAccess
    val IMAGE_GRANT_URL: SiteAddress.Api = NodeImage.GRANT_URL

    /** NodeSeek 给的授权，不给时抛出带它原话的 [SiteRefusal] */
    @SiteAccess
    fun parseImageGrant(text: String): ImageGrant = NodeImage.parseGrant(text)

    /** 把授权交给 NodeImage 核对，核对过就登录了：发到这个地址，内容是 [imageVerifyBody]，回答交给 [imageVerifyProblem] */
    @SiteAccess
    const val IMAGE_VERIFY_URL = NodeImage.VERIFY_URL

    /** NodeImage 接口的域名 */
    @SiteAccess
    const val IMAGE_API_HOST = NodeImage.API_HOST

    /** NodeImage 存图片的域名，传上去的图片和缩略图都在这里 */
    @SiteAccess
    const val IMAGE_CDN_HOST = NodeImage.CDN_HOST

    @SiteAccess
    fun imageVerifyBody(grant: ImageGrant): String = NodeImage.verifyBody(grant)

    /** 登录了时为 null，否则是给用户看的原因 */
    @SiteAccess
    fun imageVerifyProblem(status: Int, text: String): String? = NodeImage.verifyProblem(status, text)

    /** 登录后取上传密钥的地址 */
    @SiteAccess
    const val IMAGE_KEY_URL = NodeImage.API_KEY_URL
    @SiteAccess
    const val IMAGE_UPLOAD_URL = NodeImage.UPLOAD_URL

    /** 上传时放密钥的请求头和放图片的表单字段 */
    @SiteAccess
    const val IMAGE_KEY_HEADER = NodeImage.KEY_HEADER
    @SiteAccess
    const val IMAGE_FILE_FIELD = NodeImage.FILE_FIELD

    /** 超过这个大小的图片先压缩再上传 */
    @SiteAccess
    const val IMAGE_MAX_BYTES = NodeImage.MAX_BYTES

    /** 已登录时返回上传密钥 */
    @SiteAccess
    fun parseImageKey(text: String): String? = NodeImage.parseKey(text)

    /** 图床对一次上传的回答，做成了是插入正文的 Markdown；status 是回复的状态码 */
    @SiteAccess
    fun parseImageUpload(status: Int, text: String): ImageHostReply<String> = NodeImage.parseUpload(status, text)

    /** 我在图床上传过的全部图片，结果交给 [parseImageList] */
    @SiteAccess
    const val IMAGE_LIST_URL = NodeImage.LIST_URL

    @SiteAccess
    fun parseImageList(status: Int, text: String): ImageHostReply<List<HostedImage>> = NodeImage.parseList(status, text)

    /** 删除图床上的一张图片，回答交给 [parseImageDelete] */
    @SiteAccess
    fun imageDeleteUrl(id: String): String = NodeImage.deleteUrl(id)

    @SiteAccess
    fun parseImageDelete(status: Int, text: String): ImageHostReply<Unit> = NodeImage.parseDelete(status, text)

    /** 按开头的字节识别图片格式，认不出时为 null */
    @SiteAccess
    fun imageType(head: ByteArray): ImageType? = NodeImage.imageType(head)

    /** 上传的图片插入正文的写法 */
    fun imageSnippet(markdown: String): String = NodeImage.imageSnippet(markdown)

    // 写操作和响应

    /** JSON 内容的类型 */
    @SiteAccess
    const val JSON_TYPE = Requests.JSON_TYPE

    /** 站点网页发写请求时浏览器带上的请求头，app 直接发时照带 */
    @SiteAccess
    val PAGE_HEADERS: Map<String, String> = Requests.PAGE_HEADERS

    /** 写请求要带的令牌请求头，tokens 是发请求的账号存着的令牌 */
    @SiteAccess
    fun tokenHeaders(use: TokenUse, tokens: SiteTokens): Map<String, String> = Tokens.headers(use, tokens)

    /** 收到回复之后要存的令牌，不用换时为 null；header 按名字读回复头 */
    @SiteAccess
    fun renewedTokens(use: TokenUse, tokens: SiteTokens, header: (String) -> String?): SiteTokens? = Tokens.renewed(use, tokens, header)

    /** 站点网页开始加载时执行的脚本：本地存储里还没有的令牌放进 tokens 里的；tokens 两种都没有时为 null */
    @SiteAccess
    fun seedPageTokensScript(tokens: SiteTokens): String? = Tokens.seedScript(tokens)

    /** 读出站点网页本地存储里两种令牌的脚本，结果交给 [parsePageTokens] */
    @SiteAccess
    const val PAGE_TOKENS_SCRIPT = Tokens.READ_SCRIPT

    @SiteAccess
    fun parsePageTokens(json: String): SiteTokens = Tokens.parse(json)

    /** 请求签名的请求头名称 */
    @SiteAccess
    const val SIGN_HEADER = Requests.SIGN_HEADER

    /** 网页给站点接口请求算的签名，投票和转账要带 */
    @SiteAccess
    fun requestSign(method: String, url: String, userAgent: String, body: String): String = Requests.sign(method, url, userAgent, body)

    /** 只看是否成功的写操作，站点拒绝时抛出 [SiteRefusal] */
    @SiteAccess
    fun checkAccepted(text: String) {
        Responses.accepted(text)
    }

    /** 回复头 cf-mitigated 是 cfMitigated 的回复是不是 Cloudflare 的验证页 */
    @SiteAccess
    fun isChallenge(cfMitigated: String?): Boolean = Responses.isChallenge(cfMitigated)

    /** 不是验证页时，这个状态码表示请求太快、被站点拒绝了 */
    @SiteAccess
    fun isRateLimited(status: Int): Boolean = Responses.isRateLimited(status)

    /** 不成功的回复里站点说的原因，回复不是这样的 JSON 时为 null */
    @SiteAccess
    fun refusal(text: String): SiteRefusal? = Responses.refusal(text)

    /** url 是站点拦下请求时跳去的禁止扫描提醒页时，返回被拦下的那个地址（提醒页没带时为空），不是时为 null */
    @SiteAccess
    fun scanBlocked(url: String?): String? = Responses.scanBlocked(url)

    /** 站点把请求跳去禁止扫描提醒页时的原话 */
    const val SCAN_WARNING = Responses.SCAN_WARNING
}
