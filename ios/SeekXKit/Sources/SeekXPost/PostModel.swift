import Observation
import SeekXCore
import SeekXData
import SeekXUI

/// 帖子页：楼层数据、只看楼主、表态和收藏、投票、收款码和付款、交易风险提醒、页面自己的提示、正文图片的尺寸和块的展开选中；
/// 第一次取到内容时记进浏览历史、查要不要风险提醒
@Observable
final class PostModel {
    let feed: PostFeed
    let onlyOp: OnlyOp
    let reactions: PostReactions
    let votes: PostVotes
    let payments: PostPayments
    let riskAlert: PostRiskAlert
    let toasts: ToastState
    let imageSizes = ImageSizes()
    let blockStates = BlockStates()

    @ObservationIgnored private let forum: Forum
    @ObservationIgnored private let postId: Int
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var recorded = false

    init(forum: Forum, postId: Int, title: String?, commentCount: Int?) {
        self.forum = forum
        self.postId = postId
        let toasts = ToastState()
        self.toasts = toasts
        let feed = PostFeed(posts: forum.posts, postId: postId, title: title, listedCount: commentCount) { toasts.show($0) }
        self.feed = feed
        onlyOp = OnlyOp(feed: feed)
        let actions = Work { toasts.show(.failed($0.userMessage)) }
        reactions = PostReactions(reactions: forum.reactions, collections: forum.collections, postId: postId, feed: feed, actions: actions) { toasts.show($0) }
        votes = PostVotes(votes: forum.votes, actions: actions)
        payments = PostPayments(payments: forum.payments)
        riskAlert = PostRiskAlert(levels: forum.levels)
    }

    /// 打开帖子，只在第一次显示时取：从后面打开的页面返回时不重新取
    func open(floor: Int?) {
        guard !opened else { return }
        opened = true
        feed.open(floor: floor)
    }

    /// 用户要跳到本帖的某一层；只看楼主时不能跳，提示一句
    func jumpTo(_ floor: Int) {
        if onlyOp.on {
            toasts.show(.hint("只看楼主时不能跳楼层"))
        } else {
            feed.jumpTo(floor)
        }
    }

    /// 屏幕上出现了这些楼层：我是楼主时，这些楼层里回复我的通知算看过了（`Notices.floorsSeen`）
    func floorsSeen(_ floors: [Comment]) {
        forum.notices.floorsSeen(op: feed.content.op?.uid, floors: floors)
    }

    /// 取到了内容：第一次时记进浏览历史，查要不要风险提醒
    func contentLoaded() {
        recordVisit()
        riskAlert.check(feed.content)
    }

    private func recordVisit() {
        let content = feed.content
        guard !recorded, content.loaded, let title = content.title else { return }
        recorded = true
        forum.history.record(postId: postId, title: title, category: content.categoryName, readLimit: content.readLimit, op: content.op)
    }
}
