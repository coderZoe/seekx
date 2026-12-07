import Foundation
import Observation

private let markVisitedKey = "settings.markVisited"
private let hideHighLevelPostsKey = "settings.hideHighLevelPosts"
private let hidePinnedPostsKey = "settings.hidePinnedPosts"

/// app 的设置，存在本机，所有账号共用
@Observable
public final class Settings {
    @ObservationIgnored private let defaults = UserDefaults.standard

    /// 帖子列表里标出看过的帖子：标题颜色淡一些
    public var markVisited: Bool {
        didSet { defaults.set(markVisited, forKey: markVisitedKey) }
    }

    /// 不显示阅读等级比我高、点进去也看不了的帖子
    public var hideHighLevelPosts: Bool {
        didSet { defaults.set(hideHighLevelPosts, forKey: hideHighLevelPostsKey) }
    }

    /// 不显示置顶帖
    public var hidePinnedPosts: Bool {
        didSet { defaults.set(hidePinnedPosts, forKey: hidePinnedPostsKey) }
    }

    init() {
        markVisited = defaults.object(forKey: markVisitedKey) as? Bool ?? true
        hideHighLevelPosts = defaults.object(forKey: hideHighLevelPostsKey) as? Bool ?? true
        hidePinnedPosts = defaults.object(forKey: hidePinnedPostsKey) as? Bool ?? false
    }
}
