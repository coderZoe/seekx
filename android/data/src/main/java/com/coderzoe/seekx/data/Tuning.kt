package com.coderzoe.seekx.data

/* 数据层的可调参数 */

/** 原生请求连上站点最多等多久。连接一般不到一秒，15 秒还连不上多半是网断了或站点出了问题，再等也没用 */
internal const val SITE_CONNECT_TIMEOUT_MS = 15_000L

/** 原生请求等站点回应最多等多久。比连接多留 5 秒，站点忙时页面会慢一些 */
internal const val SITE_READ_TIMEOUT_MS = 20_000L

/**
 * 站点请求的名额每秒恢复几个，照登录后的限速定，大多数人都登录着。站点登录后每 0.33 秒恢复一个（每秒 3 个，
 * 没登录时每秒 10 个），这里每秒 2.5 个，留出半个给 app 管不到的请求：网页里站点脚本自己发的（登录页、过人机验证的页面）、
 * 同一账号在网页上开着的 NodeSeek X（每 5 秒查一次未读数）
 */
internal const val PACE_RATE = 2.5

/**
 * 名额最多攒几个，也就是一下子最多发几个。站点登录后最多攒约 9 个，其中 5 个立即处理、另外 4 个排队慢慢放；
 * 攒 5 个时站点那边不用排队，排队的 4 个留给 app 管不到的请求
 */
internal const val PACE_BURST = 5

/**
 * 提前取的和定时查的用到还剩几个名额为止，剩下的留给用户点的。用户点一下最多要两个请求，
 * 比如回帖：发出去以后还要取新楼层所在的那一页，留 2 个，后台再忙也能马上发出去
 */
internal const val PACE_RESERVE = 2

/**
 * 打开站点页面（HTML）的名额每秒恢复几个。Cloudflare 对同一个网络连续打开站点页面另有限制，超了回 429 要人机验证（2026-12-08 不登录实测，
 * 和站点自己限速回的 503 不是一回事）：每秒 1.5 个连开 60 秒没事，每秒 2 个开到第 32 个被拦、6 秒后再开已经放行，大约是每 10 秒 20 个。
 * 它按网络算，同一网络里浏览器开着站点的也算进去，每秒 1 个留出一半
 */
internal const val PAGE_PACE_RATE = 1.0

/** 打开页面的名额最多攒几个：攒满时一下子开 5 个，接着每秒 1 个，10 秒里最多 15 个，比 20 个留出余量 */
internal const val PAGE_PACE_BURST = 5

/** 被站点拒绝后速度最低降到每秒几个。一次请求约 0.4 秒，每秒半个时一屏的内容也就几秒取完 */
internal const val PACE_MIN_RATE = 0.5

/** 被拒后多久没再被拒就加速一档。站点的名额 3 秒就恢复满，10 秒没再被拒说明站点那边已经宽松了 */
internal const val PACE_RECOVER_MS = 10_000L

/** 每次加速加回每秒几个。从被拒时降到的一半（每秒 1.25 个）回到 2.5 个要 30 秒 */
internal const val PACE_RECOVER_STEP = 0.5

/** 读取被限速拒绝后，等名额恢复再读，最多重读几次。之前已经减了速，两次还被拒多半是站点那边忙，告诉用户稍后再试 */
internal const val READ_RETRIES = 2

/** 楼主在自己帖子里看到的楼层，攒够几层一起告诉站点看过了。网页打开一页发一次、一次带这一页的 10 层，这里也是 10 层一次 */
internal const val SEEN_FLOOR_BATCH = 10

/** 不够一批时，多久没再看到新楼层就先发掉。滑动停下 1.5 秒，这一屏已经看完，再等也不会多出新的楼层 */
internal const val SEEN_FLOOR_SETTLE_MS = 1_500L

/** 内存里最多记多少个人的等级，满了丢掉最久没看到的。一个人连同存储开销约 100 字节，500 个约 50 KB；一页最多 10 个人，看五十页才满 */
internal const val MAX_LEVELS_KEPT = 500

/** 查到的等级多久以后再看到时要重查，照 NodeSeek X 的默认值。等级跟着鸡腿升降，几分钟内很少变；过期先显示旧的、后台重查 */
internal const val LEVEL_FRESH_MS = 5 * 60_000L

/**
 * app 显示期间离上次知道未读数多久单独查一次。照 NodeSeek X 每 5 秒一次，新私信和通知最晚 5 秒出现；
 * 停着不动时每分钟 12 次，占名额的 8%（每秒 0.2 个 ÷ 2.5 个），翻页面时页面自带未读数，几乎不用单独查
 */
internal const val UNREAD_CHECK_MS = 5_000L

/** 这次运行里在内存里留几个看过的对话，再打开时先显示、不用等。最近来回的对话很少超过 20 个 */
internal const val CHATS_KEPT = 20

/** 每个留着的对话保留最近多少条私信。打开时先显示的部分，100 条翻好几屏，够看到上下文 */
internal const val CHAT_MESSAGES_KEPT = 100

/** 通知里的楼层内容每批取多少条通知的。一屏显示七八条通知，20 条两屏多，滑得快也来得及 */
internal const val NOTICE_FLOOR_BATCH = 20

/** 看到一批的第几条时开始取下一批缺的。取在一批的一半，滑到下一批之前已经取到 */
internal const val NOTICE_FLOOR_LOOKAHEAD = 10

/** 本机最多存多少层通知里的楼层内容，超过时删最早的。系统通知 100 条各 1 层，回复和 @ 共 100 条各 2 层 */
internal const val MAX_SNIPPET_FLOORS = 300

/** 每个身份的浏览历史最多记多少个帖子，超过时删掉最久没看的。实际一条约 170 到 190 字节，500 条不到 100 KB */
internal const val MAX_VISITS = 500

/** 每个账号最多存多少份回复和编辑的草稿（发帖的那一份不算），超过时删掉最久没改过的那份。草稿是没发出去的话，太多也找不回来用；50 份长帖加起来也就几百 KB */
internal const val MAX_DRAFTS = 50

/** 每个身份最多记多少条搜索历史，照网页搜索框的 10 条：搜索框下面一眼看完，再多就要翻 */
internal const val MAX_SEARCH_HISTORY = 10

/** 每个身份最多屏蔽多少个帖子，超过时最早屏蔽的那个不再屏蔽。首页只列最近有动静的帖子，屏蔽得最早的那些多半早就沉下去了 */
internal const val MAX_BLOCKED_POSTS = 1000

/**
 * 人机验证等多久还没通过才亮出验证卡片让用户点。多数时候一秒内自动通过（登录页实测），等一会儿免得卡片闪一下就没了；
 * 要令牌的验证页提前就在跑，用的时候多半已经通过，不用等
 */
internal const val VERIFICATION_QUIET_MS = 1_200L

/** ECH 公钥最少留多久（秒）。DNS 记录的有效期一般一两分钟，太短时也留够一分钟，免得接连的请求一次次去查；公钥换了握手会被拒，那时马上重查 */
internal const val ECH_KEYS_MIN_TTL_S = 60L

/**
 * 网页和原生请求不走同一条路时（直连；WebView 走不了 App 代理），打开站点网页之前照网页会走的路试连站点，最多等多久。国内连 Cloudflare 往返常在 200 到 400 毫秒，
 * 第一个包丢了系统 1 秒后重发、再丢 3 秒，5 秒还连不上就是连不到；被污染的地址常常不回应，不先试的话网页要干等到加载超时
 */
internal const val SITE_PAGE_REACH_TIMEOUT_MS = 5_000

/**
 * App 代理：本机转发连代理服务器、请它接到站点各最多等多久，也是转发等 app 发来请求头最多等多久。
 * 代理多半在本机或局域网，几毫秒就通；在远处时国内往返几百毫秒，丢包重发也在几秒内，10 秒还不通就是连不上
 */
internal const val PROXY_CONNECT_TIMEOUT_MS = 10_000

/** App 代理：本机转发每次在两边之间搬多少字节。TLS 一条记录最长 16 KB，一次搬一整条 */
internal const val RELAY_BUFFER_BYTES = 16_384

/** App 代理：本机转发收的请求头最长多少字节。OkHttp 和网页发来的 CONNECT 请求头都不到 1 KB，超过 8 KB 就不是 app 自己发的 */
internal const val RELAY_HEAD_MAX_BYTES = 8_192

/** 被 Cloudflare 拦下时，过验证的隐藏网页最多等多久第一次加载完。验证页要跑 Cloudflare 的脚本，网络慢时更久，给得宽一些 */
internal const val CHALLENGE_PAGE_LOAD_TIMEOUT_MS = 45_000L

/**
 * 绑 Telegram 时，后台打开站点设置页、加载 Telegram 的登录组件，到授权页交给用户最多等多久。和过验证的隐藏网页一样给 45 秒：
 * 要开一个站点网页、再从 telegram.org 取脚本，网络慢时更久；连不上 telegram.org 时组件既不报错也不回应，不设上限会一直等。授权页出来以后由用户操作，不再计时
 */
internal const val TELEGRAM_PAGE_TIMEOUT_MS = 45_000L


/**
 * 短信动态验证时隔多久问一次站点收到短信没有，照网页的 5 秒。用户发出短信后什么时候到站点不知道，站点收到时也不会告诉 app，
 * 只能去问；一次问一个请求，5 秒一次只占名额的 8%（每秒 0.2 个 ÷ 2.5 个）
 */
internal const val SMS_CHECK_INTERVAL_MS = 5_000L

/** 短信动态验证最多问几次，照网页的 12 次：连同间隔一共 1 分钟，短信一般几秒到几十秒送到，1 分钟还没到多半是号码或内容不对 */
internal const val SMS_CHECK_TIMES = 12

/** 图片超过图床上限要重新压缩时的画质。85 是 JPEG 和 WebP 常用的画质和体积的平衡点，看不出糊，体积小很多 */
internal const val IMAGE_COMPRESS_QUALITY = 85

/**
 * 换头像时解出来给人裁的图，最长边不超过多少像素。头像只有 100 见方，2048 已经比手机屏幕宽，拖动、放大时看着清楚；
 * 再大占的内存成倍涨（2048 见方约 16 MB）
 */
internal const val AVATAR_DECODE_MAX_SIDE = 2048

/** 头像和表情的磁盘缓存最多占多大：120 MB。各处反复用到、每个几十 KB，能存几千个，留得久就少重新下载 */
internal const val REUSED_IMAGE_CACHE_BYTES = 120L * 1024 * 1024

/**
 * 别的站点图片（帖子里的图、看大图、图床里的图）的磁盘缓存最多占多大：80 MB。这些图原样存下，一张常有一两 MB、
 * 大多只看一次，一个图帖就有七八到十几 MB，单独一份上限，满了先删它们，不挤掉头像和表情
 */
internal const val PHOTO_CACHE_BYTES = 80L * 1024 * 1024

/** 解视频表情时每次等解码器腾出一块缓冲最多多久：10 毫秒，等不到就先去取解好的帧，不会卡在一处 */
internal const val VIDEO_DEQUEUE_TIMEOUT_US = 10_000L

/** 一个视频表情最多解多久，超过就当解不出来，不让一个表情一直占着解码器 */
internal const val VIDEO_DECODE_DEADLINE_MS = 5_000L

/** 视频表情最后一帧显示多久。后面没有下一帧，算不出间隔，按常见的每秒 25 帧算 40 毫秒 */
internal const val VIDEO_LAST_FRAME_MS = 40

/** 测连接时每一步（TCP 连接、TLS 握手、HTTP 请求）最多等多久。正常几百毫秒就有回应，10 秒还没有，多半是被拦下来不回应了 */
internal const val CHECK_STEP_TIMEOUT_MS = 10_000

/**
 * Cloudflare 节点测速时，连接和握手各最多等多久。国内连 Cloudflare 往返常在 200 到 400 毫秒，还会丢包；
 * 第一个包丢了系统 1 秒后重发，再丢一次要到 3 秒，5 秒能容下两次重发
 */
internal const val CLOUDFLARE_TIMEOUT_MS = 5_000

/**
 * 直连的请求连不上时，离上次测速多久以内不再重新测。一次测速是列表里的节点各握一次手，几秒测完；
 * 连不上常常是一阵一阵的，一阵里接连好几个请求出错，测一次就够了
 */
internal const val NODE_REMEASURE_GAP_MS = 30_000L

/**
 * 找更快的节点时，Cloudflare 的地址段每多大一块挑一个地址测：/20 是 4096 个地址一块，公布的 15 段一共切成 376 块。
 * 切得太细要测几千个，太粗又会漏掉线路不一样的块；376 个十几秒测完
 */
internal const val SCAN_BLOCK_BITS = 20

/** 找更快的节点时，先测连接最多等多久。要找的是比现有的快的，2 秒还连不上的不会快 */
internal const val SCAN_CONNECT_TIMEOUT_MS = 2_000

/** 找更快的节点时同时连几个。太多手机和路由器的连接表吃不消；32 个时 376 个地址分十几轮测完，一轮最多等 [SCAN_CONNECT_TIMEOUT_MS] */
internal const val SCAN_PARALLEL = 32

/** 连接最快的多少个再真握手一次。有的块连得上但不给网站用，握不了手；挑 20 个够从里面找出几个能用又快的 */
internal const val SCAN_HANDSHAKES = 20

/** 找到的一次最多加进列表几个。要的只是更快的，加多了列表变长、自动优选每次也要多测 */
internal const val SCAN_ADDS_MAX = 5
