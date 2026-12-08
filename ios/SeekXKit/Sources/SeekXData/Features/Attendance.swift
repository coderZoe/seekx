@_spi(SiteAccess) import SeekXCore

/// 签到：今天免费投喂鸡腿的次数
public final class Attendance {
    private let site: SiteClient

    init(site: SiteClient) {
        self.site = site
    }

    /// 今天免费投喂鸡腿用了几次、一共几次
    public func freeLikes() async throws -> FreeLikes {
        try await site.read(NodeSeek.freeLikeUrl) { try NodeSeek.parseFreeLikes($0) }
    }
}
