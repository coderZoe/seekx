@_spi(SiteAccess) import SeekXCore

/// 帖子里的投票：看结果、投票。站点拒绝时抛出站点的原话
public final class Votes {
    private let site: SiteClient

    init(site: SiteClient) {
        self.site = site
    }

    public func load(_ id: Int) async throws -> VoteInfo {
        try await site.read(NodeSeek.voteUrl(id)) { try NodeSeek.parseVote($0) }
    }

    /// 投票，返回投票后的结果。投了不能改
    public func cast(_ id: Int, optionIds: [Int]) async throws -> VoteInfo {
        try NodeSeek.checkAccepted(try await site.post(NodeSeek.castVoteRequest(optionIds)))
        return try await load(id)
    }

    /// 新建投票，返回投票编号，插进正文后发出才会显示。建了不能改
    public func create(title: String, multiple: Bool, isPublic: Bool, options: [String]) async throws -> Int {
        try NodeSeek.parseCreatedVote(try await site.post(NodeSeek.createVoteRequest(title: title, multiple: multiple, isPublic: isPublic, options: options)))
    }
}
