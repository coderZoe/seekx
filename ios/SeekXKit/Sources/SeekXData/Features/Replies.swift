@_spi(SiteAccess) import SeekXCore

/// 回复：回帖、编辑自己的楼层和主楼。站点拒绝时抛出站点的原话
public final class Replies {
    private let site: SiteClient

    init(site: SiteClient) {
        self.site = site
    }

    public func send(postId: Int, content: String) async throws -> SubmitResult {
        try await submit(NodeSeek.newCommentRequest(postId: postId, content: content))
    }

    public func editComment(_ commentId: Int, content: String) async throws -> SubmitResult {
        try await submit(NodeSeek.editCommentRequest(commentId: commentId, content: content))
    }

    /// 编辑主楼，站点要求同时带上标题和阅读权限
    public func editPost(_ postId: Int, title: String, readLimit: ReadLimit?, content: String) async throws -> SubmitResult {
        try await submit(NodeSeek.editPostRequest(postId: postId, title: title, readLimit: readLimit, content: content))
    }

    private func submit(_ request: SiteRequest) async throws -> SubmitResult {
        try NodeSeek.parseSubmit(try await site.post(request))
    }
}
