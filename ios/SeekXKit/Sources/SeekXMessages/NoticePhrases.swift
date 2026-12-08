import SeekXCore
import SeekXData

/* 通知列表的标题，和通知里写在名字后面的"做了什么" */

extension NoticeTab {
    var title: String {
        switch self {
        case .reactions: "收到的赞和鸡腿"
        case .following: "关注的人"
        case .comments: "收到的评论和@"
        case .system: "系统通知"
        }
    }
}

let newPostLabel = "发布了新帖子"

extension Reaction {
    var onComment: String { self == .upvote ? "星辰点赞了你的评论" : "给你的评论投喂了鸡腿" }

    var onPost: String { self == .upvote ? "星辰点赞了你的帖子" : "给你的帖子投喂了鸡腿" }
}

extension CommentRelation {
    var label: String {
        switch self {
        case .reply(let floor): floor == 0 ? "回复了你的帖子" : "回复了你的评论"
        case .quote(let floor): floor == 0 ? "引用了你的帖子" : "引用了你的评论"
        case .postComment: "评论了你的帖子"
        case .mention: "提到了你"
        }
    }
}
