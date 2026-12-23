import Foundation

/// floor 是发布后所在的楼层
public struct SubmitResult: Hashable, Sendable {
    public let floor: Int?
}

/// 站点的内容接口：发评论、编辑评论和主楼、发新帖，请求和网页编辑器发出的一致
enum ContentApi {
    private static let newComment = "new-comment"
    private static let editComment = "edit-comment"
    private static let editDiscussion = "edit-discussion"
    private static let newDiscussion = "new-discussion"
    /// 网页编辑器每次发请求带一个随机的 16 位令牌
    private static let csrfHeader = "csrf-token"
    private static let csrfLength = 16
    private static let csrfCharacters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    private static let redirectFloor = UTF16Regex("#(\\d+)$")

    static func newRequest(postId: Int, content: String) -> SiteRequest {
        request(newComment, ["content": content, "mode": newComment, "postId": postId])
    }

    static func editRequest(commentId: Int, content: String) -> SiteRequest {
        request(editComment, ["content": content, "mode": editComment, "commentId": commentId])
    }

    static func editPostRequest(postId: Int, title: String, readLimit: ReadLimit?, content: String) -> SiteRequest {
        request(editDiscussion, ["content": content, "mode": editDiscussion, "title": title, "postId": postId, "rank": ReadLimit.rankOf(readLimit)])
    }

    /// 新帖：标题、板块（分区的代号）、阅读限制和正文，字段的先后照网页
    static func newPostRequest(title: String, category: String, readLimit: ReadLimit?, content: String) -> SiteRequest {
        request(newDiscussion, ["content": content, "mode": newDiscussion, "title": title, "category": category, "rank": ReadLimit.rankOf(readLimit)])
    }

    static func submitted(_ text: String) throws -> SubmitResult {
        let redirect = try Responses.accepted(text).string("redirectHash")
        return SubmitResult(floor: redirect.flatMap { redirectFloor.firstMatch(in: $0)?.group(1) }.flatMap { Int($0) })
    }

    /// 发新帖成功后新帖的 id：网页跳到站点回的 redirect（新帖的地址），从里面取；认不出时为 nil
    static func published(_ text: String) throws -> Int? {
        try Responses.accepted(text).string("redirect").flatMap(Posts.link)?.postId
    }

    private static func request(_ mode: String, _ fields: KeyValuePairs<String, Any?>) -> SiteRequest {
        let token = String((0..<csrfLength).map { _ in csrfCharacters.randomElement()! })
        return SiteRequest(path: "/api/content/\(mode)", body: JSONWriter.object(fields), headers: [csrfHeader: token])
    }
}
