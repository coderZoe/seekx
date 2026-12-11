import Combine
import Foundation

/// 消息页上数出来的两样：底部"消息"的角标数，和哪几种消息都看过了；跟着通知列表、私信列表变，算出来的真变了才通知
public final class InboxSummary: ObservableObject {
    /// 消息页上所有数字加起来，底部"消息"的角标用它：通知列表和系统通知没看过的条数，加上每个私信对方发来没看的条数，数不出几条的私信按 1 条算
    @Published public private(set) var unread = 0

    /// 哪几种消息现在都看过了：列表取到了、里面没有没看的，这几种的系统通知可以收掉
    @Published public private(set) var allRead: Set<InboxKind> = []

    init(notices: Notices, chats: Chats) {
        let lists = notices.$lists.combineLatest(chats.$conversations)
        lists
            .map { lists, conversations in
                NoticeTab.allCases.reduce(0) { $0 + lists.unread($1) } + (conversations ?? []).reduce(0) { $0 + ($1.unread ?? 1) }
            }
            .removeDuplicates()
            .assign(to: &$unread)
        lists
            .map { lists, conversations in
                Set(InboxKind.allCases.filter { kind in
                    if let tab = kind.tab { return lists.notices(tab)?.allSatisfy(\.viewed) == true }
                    return conversations?.allSatisfy { $0.unread == 0 } == true
                })
            }
            .removeDuplicates()
            .assign(to: &$allRead)
    }
}
