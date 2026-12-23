import Combine
import Foundation

private let markVisitedKey = "settings.markVisited"
private let hideHighLevelPostsKey = "settings.hideHighLevelPosts"
private let hidePinnedPostsKey = "settings.hidePinnedPosts"
private let showLevelsKey = "settings.showLevels"
private let showSignaturesKey = "settings.showSignatures"
private let blockedRepliesKey = "settings.blockedReplies"
private let appearanceKey = "settings.appearance"
private let offerDraftsKey = "settings.offerDrafts"
private let mutedKindsKey = "settings.mutedKinds"
private let notificationTipClosedKey = "settings.notificationTipClosed"

/// app 的外观：跟着系统，或者一直浅色、一直深色
public enum Appearance: String, CaseIterable, Sendable {
    // 存在本机的值写死，不跟着名字变；下面几个选项也是
    case system = "system", light = "light", dark = "dark"
}

/// 帖子里屏蔽的人的回复怎么显示：不显示（和网页一样），或者折成一行、点开再看
public enum BlockedReplies: String, CaseIterable, Sendable {
    case hidden = "hidden", folded = "folded"
}

/// app 的设置，存在本机，所有账号共用；要跟着设置变的界面盯着它
public final class Settings: ObservableObject {
    private let defaults = UserDefaults.standard

    /// 帖子列表里标出看过的帖子：标题颜色淡一些
    @Published public var markVisited: Bool {
        didSet { defaults.set(markVisited, forKey: markVisitedKey) }
    }

    /// 不显示阅读等级比我高、点进去也看不了的帖子
    @Published public var hideHighLevelPosts: Bool {
        didSet { defaults.set(hideHighLevelPosts, forKey: hideHighLevelPostsKey) }
    }

    /// 不显示置顶帖
    @Published public var hidePinnedPosts: Bool {
        didSet { defaults.set(hidePinnedPosts, forKey: hidePinnedPostsKey) }
    }

    /// 帖子里楼层作者的名字后面显示他的等级，要一个个人去查
    @Published public var showLevels: Bool {
        didSet { defaults.set(showLevels, forKey: showLevelsKey) }
    }

    /// 帖子里楼层下面显示作者的签名
    @Published public var showSignatures: Bool {
        didSet { defaults.set(showSignatures, forKey: showSignaturesKey) }
    }

    /// 帖子里屏蔽的人的回复怎么显示
    @Published public var blockedReplies: BlockedReplies {
        didSet { defaults.set(blockedReplies.rawValue, forKey: blockedRepliesKey) }
    }

    /// app 的外观
    @Published public var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: appearanceKey) }
    }

    /// 打开编辑框时拿出没发出去的草稿接着写；关掉时照样存，只是不拿出来
    @Published public var offerDrafts: Bool {
        didSet { defaults.set(offerDrafts, forKey: offerDraftsKey) }
    }


    /// 设置里关掉的几种消息，这几种不发系统通知
    @Published public private(set) var mutedKinds: Set<InboxKind> {
        didSet { defaults.set(mutedKinds.map(\.rawValue).sorted(), forKey: mutedKindsKey) }
    }

    /// 消息页顶上"打开消息通知"的提示点了叉，不再出现
    @Published public private(set) var notificationTipClosed: Bool {
        didSet { defaults.set(notificationTipClosed, forKey: notificationTipClosedKey) }
    }

    /// 发不发这一种消息的系统通知
    public func setNotified(_ kind: InboxKind, _ notified: Bool) {
        if notified { mutedKinds.remove(kind) } else { mutedKinds.insert(kind) }
    }

    public func closeNotificationTip() {
        notificationTipClosed = true
    }

    init() {
        markVisited = defaults.object(forKey: markVisitedKey) as? Bool ?? true
        hideHighLevelPosts = defaults.object(forKey: hideHighLevelPostsKey) as? Bool ?? true
        hidePinnedPosts = defaults.object(forKey: hidePinnedPostsKey) as? Bool ?? false
        showLevels = defaults.object(forKey: showLevelsKey) as? Bool ?? false
        showSignatures = defaults.object(forKey: showSignaturesKey) as? Bool ?? false
        blockedReplies = (defaults.string(forKey: blockedRepliesKey)).flatMap(BlockedReplies.init(rawValue:)) ?? .hidden
        appearance = defaults.string(forKey: appearanceKey).flatMap(Appearance.init(rawValue:)) ?? .system
        offerDrafts = defaults.object(forKey: offerDraftsKey) as? Bool ?? true
        mutedKinds = Set((defaults.stringArray(forKey: mutedKindsKey) ?? []).compactMap(InboxKind.init(rawValue:)))
        notificationTipClosed = defaults.bool(forKey: notificationTipClosedKey)
    }
}
