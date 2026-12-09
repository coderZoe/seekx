import SeekXCore
import SeekXData
import SeekXEditor
import SeekXUI

/// 把自己的帖子设为私有，照网页：标题和正文不动，阅读限制改成私有；公开帖子改成私有先确认扣费，改好后重取主楼那一页
final class PostPrivacy {
    /// 扣费确认
    let fee = FeeConfirm()
    private let replies: Replies
    private let postId: Int
    private let feed: PostFeed
    private let actions: Work
    private let toast: (Toast) -> Void

    init(replies: Replies, postId: Int, feed: PostFeed, actions: Work, toast: @escaping (Toast) -> Void) {
        self.replies = replies
        self.postId = postId
        self.feed = feed
        self.actions = actions
        self.toast = toast
    }

    /// 已经是私有时不能再设
    var available: Bool { feed.content.readLimit != .private }

    func makePrivate() {
        guard let title = feed.content.title else { return }
        fee.check(NodeSeek.editPostFee(before: feed.content.readLimit, after: .private)) { [actions, replies, postId, feed, toast] in
            actions.launch {
                let main = try await feed.mainFloor()
                _ = try await replies.editPost(postId, title: title, readLimit: .private, content: main.markdown)
                toast(.done("已设为私有"))
                feed.reloadFloor(main.floor)
            }
        }
    }
}
