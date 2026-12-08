@_spi(SiteAccess) import SeekXCore

/// 用户的等级：按 uid 查站点上的用户信息
public final class MemberLevels {
    private let site: SiteClient

    init(site: SiteClient) {
        self.site = site
    }

    /// 现在查一次这个人的等级，查不到时为 nil、记进日志
    public func fresh(_ uid: Int) async -> Int? {
        do {
            return try await site.read(NodeSeek.memberLevelUrl(uid)) { try NodeSeek.parseMemberLevel($0) }
        } catch {
            if !(error is CancellationError) { Diagnostics.failed("查等级", error) }
            return nil
        }
    }
}
