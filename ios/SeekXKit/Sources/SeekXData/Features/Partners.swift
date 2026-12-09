@_spi(SiteAccess) import SeekXCore

/// 站点的合作商家和友站链接，照网页那两页取
public final class Partners {
    private let site: SiteClient

    init(site: SiteClient) {
        self.site = site
    }

    public func providers() async throws -> ProvidersPage {
        try await site.read(NodeSeek.providersPage) { try NodeSeek.parseProviders($0) }
    }

    public func friends() async throws -> FriendsPage {
        try await site.read(NodeSeek.friendsPage) { try NodeSeek.parseFriends($0) }
    }
}
