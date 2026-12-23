import Foundation

/// 消息：未读数、评论和 @ 的通知、私信（系统通知也是私信）的地址、请求和解析。站点拒绝时抛出 `SiteRefusal`
enum Inbox {
    /// 系统通知是这个账号发来的私信
    static let systemUid = 5230

    static let unreadUrl = siteApi("/api/notification/unread-count")
    /// 别人在我的帖子下的评论，网页叫"回复主题"
    static let replyListUrl = siteApi("/api/notification/reply-to-me/list")
    /// 正文标记了我的评论，"回复"和"引用"按钮都算
    static let mentionListUrl = siteApi("/api/notification/at-me/list")
    static let conversationListUrl = siteApi("/api/notification/message/list")

    private static let conversations = "msgArray"
    private static let notices = "data"
    private static let createdAt = "created_at"

    /// 网页上和某人私信的页面 /notification#/message?mode=talk&to=uid，参数的先后不定
    private static let chatPath = UTF16Regex("^/notification/?#/message\\?([^#]*)$")

    /// 和某人的私信内容，uid 为 `systemUid` 时是系统通知
    static func chatUrl(_ uid: Int) -> SiteAddress { siteApi("/api/notification/message/with/\(uid)") }

    /// 网页上和 uid 私信的页面地址
    static func chatPage(_ uid: Int) -> String { "\(NodeSeek.baseUrl)/notification#/message?mode=talk&to=\(uid)" }

    /// 私信页面地址里对方的 uid，别的地址为 nil
    static func chatLink(_ url: String) -> Int? {
        guard let query = SiteLinks.path(url).flatMap({ chatPath.wholeMatch(in: $0)?.group(1) }) else { return nil }
        var params: [String: String] = [:]
        for pair in query.split(separator: "&", omittingEmptySubsequences: false) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            params[String(parts[0])] = parts.count > 1 ? String(parts[1]) : ""
        }
        return params["mode"] == "talk" ? params["to"].flatMap { Int($0) } : nil
    }

    static func markRepliesViewed(_ ids: [Int]) -> SiteRequest { markViewed("reply-to-me", "replys", ids) }

    static func markMentionsViewed(_ ids: [Int]) -> SiteRequest { markViewed("at-me", "atMe", ids) }

    static func markMessagesViewed(_ ids: [Int]) -> SiteRequest { markViewed("message", "messages", ids) }

    /// 楼主打开自己帖子的一页时网页发的：这些楼层（评论编号）里回复我的通知看过了
    static func markFloorRepliesViewed(_ commentIds: [Int]) -> SiteRequest {
        SiteRequest(path: "/api/notification/reply-to-me/markViewedComments", body: Requests.json(["comments": commentIds]))
    }

    static func sendRequest(receiverUid: Int, content: String, markdown: Bool) -> SiteRequest {
        SiteRequest(
            path: "/api/notification/message/send",
            body: Requests.json(["receiverUid": receiverUid, "content": content, "markdown": markdown])
        )
    }

    /// 评论和我的关系：评论内容里回复或引用了我的哪一层；还没取到评论内容时只能从所在列表判断
    static func relation(_ notice: CommentNotice, _ snippet: FloorSnippet?, myName: String?) -> CommentRelation {
        if let target = target(snippet, myName) {
            return target.kind == .quote ? .quote(floor: target.floor) : .reply(floor: target.floor)
        }
        return notice.mentionId != nil ? .mention : .postComment
    }

    /// 评论回复或引用了我的那一层，通知里要显示我在那一层的原话；指向主楼时只显示帖子标题，为 nil
    static func originalFloor(_ snippet: FloorSnippet?, myName: String?) -> Int? {
        target(snippet, myName).map(\.floor).flatMap { $0 > 0 ? $0 : nil }
    }

    /// 评论内容里第一个回复或引用我的
    private static func target(_ snippet: FloorSnippet?, _ myName: String?) -> SnippetTarget? {
        guard let myName else { return nil }
        return snippet?.targets.first { $0.name == myName }
    }

    static func unread(_ text: String) throws -> UnreadCounts { unreadCounts(try Responses.accepted(text).object("unreadCount")) }

    /// 未读数接口和页面里的 unViewedCount 一样分成这几项，另有一项 all 是它们的和
    static func unreadCounts(_ counts: JSONObject?) -> UnreadCounts {
        UnreadCounts(message: counts?.int("message") ?? 0, atMe: counts?.int("atMe") ?? 0, reply: counts?.int("reply") ?? 0)
    }

    /// 和网页一样按对方去重，自己发出的最后一条算已读
    static func conversations(_ text: String, myUid: Int) throws -> [Conversation] {
        try Responses.accepted(text).objects(conversations).compactMap { conversation($0, myUid) }
            .uniqued(by: { $0.peer.uid })
            .sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }
    }

    static func commentNotices(replies: String, mentions: String) throws -> [CommentNotice] {
        let fromReplies = try Responses.accepted(replies).objects(notices).compactMap { commentNotice($0, mention: false) }
        let fromMentions = try Responses.accepted(mentions).objects(notices).compactMap { commentNotice($0, mention: true) }
        var merged: [Int: CommentNotice] = [:]
        var order: [Int] = []
        for notice in fromReplies + fromMentions {
            if let existing = merged[notice.commentId] {
                merged[notice.commentId] = combine(existing, notice)
            } else {
                merged[notice.commentId] = notice
                order.append(notice.commentId)
            }
        }
        return order.compactMap { merged[$0] }.sorted { ($0.time ?? .distantPast) > ($1.time ?? .distantPast) }
    }

    static func chat(_ text: String) throws -> Chat {
        let json = try Responses.accepted(text)
        return Chat(peer: json.object("talkTo").flatMap(chatPeer), messages: json.objects(conversations).compactMap(chatMessage).uniqued(by: \.id))
    }

    static func blocks(_ text: String, markdown: Bool) -> [Block] {
        markdown ? Markdown.blocks(text) : Markdown.plainBlocks(text)
    }

    /// 按发送时间从旧到新的原始消息，系统通知也是这个结构
    static func messages(_ text: String) throws -> [JSONObject] { try Responses.accepted(text).objects(conversations) }

    /// 标记通知已读，list 是接口路径里的列表名，field 是内容里的字段名
    private static func markViewed(_ list: String, _ field: String, _ ids: [Int]) -> SiteRequest {
        SiteRequest(path: "/api/notification/\(list)/markViewed", body: JSONWriter.object([field: ids]))
    }

    private static func conversation(_ json: JSONObject, _ myUid: Int) -> Conversation? {
        guard let sender = json.int("sender_id"), let receiver = json.int("receiver_id"), let lastId = json.int("max_id") else { return nil }
        let sentByMe = sender == myUid
        return Conversation(
            peer: SiteUser(uid: sentByMe ? receiver : sender, name: json.string(sentByMe ? "receiver_name" : "sender_name")),
            lastId: lastId,
            preview: json.string("content") ?? "",
            time: json.date(createdAt),
            unread: !sentByMe && !json.flag("viewed")
        )
    }

    private static func commentNotice(_ json: JSONObject, mention: Bool) -> CommentNotice? {
        guard let id = json.int("id"), let commentId = json.int("comment_id"),
              let postId = json.int("post_id"), let floor = json.int("floor_id") else { return nil }
        return CommentNotice(
            commentId: commentId,
            replyId: mention ? nil : id,
            mentionId: mention ? id : nil,
            viewed: json.flag("viewed"),
            floor: FloorRef(postId: postId, floor: floor),
            title: json.string("title") ?? "",
            user: SiteUser(uid: json.int("commenter_id"), name: json.string("commenter_name")),
            time: json.date(createdAt)
        )
    }

    /// 两个列表各记各的已读状态，有一边没看就算没看
    private static func combine(_ first: CommentNotice, _ second: CommentNotice) -> CommentNotice {
        var combined = first
        combined.replyId = first.replyId ?? second.replyId
        combined.mentionId = first.mentionId ?? second.mentionId
        combined.viewed = first.viewed && second.viewed
        return combined
    }

    private static func chatPeer(_ json: JSONObject) -> ChatPeer? {
        guard let uid = json.int("member_id"), let level = json.int("rank") else { return nil }
        return ChatPeer(user: SiteUser(uid: uid, name: json.string("member_name")), level: level)
    }

    private static func chatMessage(_ json: JSONObject) -> ChatMessage? {
        guard let id = json.int("id"), let sender = json.int("sender_id") else { return nil }
        let text = json.string("content") ?? ""
        return ChatMessage(
            id: id,
            senderUid: sender,
            viewed: json.flag("viewed"),
            time: json.date(createdAt),
            text: text,
            blocks: blocks(text, markdown: json.flag("is_markdown"))
        )
    }
}
