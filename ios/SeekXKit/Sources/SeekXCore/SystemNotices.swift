import Foundation

/// 解析系统通知。这些固定文字由站点生成，认不出的格式归到 `SystemNotice.Kind.other`
enum SystemNotices {
    private static let upvoteText = "星辰点赞"
    private static let likeText = "投喂鸡腿"
    private static let userLink = "\\[([^\\]]*)\\]\\(([^)]*)\\)"
    private static let reaction = "(\(upvoteText)|\(likeText))"

    /// 您的 [评论](…/post-1-2#3) 被用户 [名字](…/space/4) 星辰点赞
    private static let commentReacted = UTF16Regex("^您的 \\[[^\\]]*\\]\\(([^)]*)\\) 被用户 \(userLink) \(reaction)\\s*$")
    /// 您的帖子『[标题](…/post-1-1)』被用户 [名字](…/space/4) 投喂鸡腿
    private static let postReacted = UTF16Regex("(?s)^您的帖子『\\[(.*)\\]\\(([^)]*)\\)』被用户 \(userLink) \(reaction)\\s*$")
    /// 你关注的用户[名字](…/space/4)发布了一篇[新的帖子](…/post-1-1)
    private static let newPost = UTF16Regex("^你关注的用户\(userLink)发布了一篇\\[[^\\]]*\\]\\(([^)]*)\\)\\s*$")

    static func parse(_ text: String) throws -> [SystemNotice] { try Inbox.messages(text).compactMap(notice).uniqued(by: \.id) }

    private static func notice(_ json: JSONObject) -> SystemNotice? {
        guard let id = json.int("id") else { return nil }
        let content = json.string("content") ?? ""
        let kind: SystemNotice.Kind = kind(of: content) ?? .other(blocks: Inbox.blocks(content, markdown: json.flag("is_markdown")))
        return SystemNotice(id: id, viewed: json.flag("viewed"), time: json.date("created_at"), kind: kind)
    }

    private static func kind(of content: String) -> SystemNotice.Kind? {
        if let match = commentReacted.firstMatch(in: content),
           let post = Posts.link(match.group(1) ?? ""), let floor = post.floor,
           let user = user(match.group(2), match.group(3)) {
            return .commentReacted(user: user, reaction: reaction(match.group(4)), floor: FloorRef(postId: post.postId, floor: floor))
        }
        if let match = postReacted.firstMatch(in: content),
           let post = Posts.link(match.group(2) ?? ""),
           let user = user(match.group(3), match.group(4)) {
            return .postReacted(user: user, reaction: reaction(match.group(5)), postId: post.postId, title: match.group(1) ?? "")
        }
        if let match = newPost.firstMatch(in: content),
           let post = Posts.link(match.group(3) ?? ""),
           let user = user(match.group(1), match.group(2)) {
            return .newPost(user: user, postId: post.postId)
        }
        return nil
    }

    /// 通知里链到主页的用户，链接不是用户主页时为 nil
    private static func user(_ name: String?, _ url: String?) -> SiteUser? {
        Members.spaceLink(url ?? "").map { SiteUser(uid: $0, name: name ?? "") }
    }

    private static func reaction(_ text: String?) -> Reaction { text == upvoteText ? .upvote : .like }
}
