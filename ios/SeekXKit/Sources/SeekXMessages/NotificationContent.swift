import Foundation
import SeekXCore
import SeekXData
import SeekXUI

/// 通知展开后最多列几条，再多的写"还有 N 条"
private let notificationLines = 5

extension InboxKind {
    /// 一种消息在通知里的名字，和消息页一样
    public var label: String {
        switch self {
        case .comments: "评论和@"
        case .chats: "私信"
        case .reactions: "赞和鸡腿"
        case .following: "关注的人"
        case .system: "系统通知"
        }
    }

    /// 有 count 条时通知的标题
    fileprivate func countTitle(_ count: Int) -> String {
        switch self {
        case .comments: "\(count) 条新的评论和@"
        case .chats: "\(count) 条新私信"
        case .reactions: "\(count) 条新的赞和鸡腿"
        case .following: "关注的人发了 \(count) 篇新帖"
        case .system: "\(count) 条新的系统通知"
        }
    }
}

/// 点开系统通知后去哪
public enum NotificationTarget: Hashable, Sendable {
    /// 消息页里的一个通知列表
    case notices(NoticeTab)
    /// 和某人的对话
    case chat(uid: Int, name: String?)
    /// 消息页
    case messages
}

/// 一种消息的系统通知上写什么：标题、正文（几条时一条一行）、右边是谁的头像（没有时为 nil）、几条、最新一条的时间，以及点开去哪
struct NotificationContent {
    let title: String
    let body: String
    let avatar: Int?
    let count: Int
    let time: Date?
    let target: NotificationTarget
}

extension InboxAlert {
    /// 写出是谁、做了什么的样子；contents 是通知里的楼层内容，还没取到的楼层只写做了什么
    func content(_ contents: FloorContents) -> NotificationContent {
        let newest = items[0]
        let peers = Set(items.compactMap { item -> Int? in
            if case .message(let peer, _) = item { return peer.uid }
            return nil
        })
        if kind == .chats, peers.count == 1, case .message(let peer, _) = newest {
            let name = nameOrUid(peer.name, peer.uid)
            let texts = items.reversed().map { $0.describe(contents).text ?? "" }
            let body = items.count > 1 ? lines(texts) : (texts.last ?? "")
            return NotificationContent(title: items.count > 1 ? "\(name)（\(items.count) 条）" : name, body: body, avatar: peer.uid, count: items.count, time: newest.time, target: target)
        }
        if items.count == 1 {
            let line = newest.describe(contents)
            let title = line.who.map { nameOrUid($0.name, $0.uid) } ?? kind.label
            return NotificationContent(title: title, body: line.withoutName, avatar: line.who?.uid, count: 1, time: newest.time, target: target)
        }
        let texts = items.map { $0.describe(contents).withName }
        return NotificationContent(title: kind.countTitle(items.count), body: lines(texts), avatar: newest.who?.uid, count: items.count, time: newest.time, target: target)
    }

    /// 点开去哪：私信只有一个人时进和他的对话，几个人时进消息页；别的进消息页里对应的通知列表
    private var target: NotificationTarget {
        if let tab = kind.tab { return .notices(tab) }
        var peers: [Int: SiteUser] = [:]
        for item in items {
            if case .message(let peer, _) = item, let uid = peer.uid { peers[uid] = peer }
        }
        guard peers.count == 1, let (uid, peer) = peers.first else { return .messages }
        return .chat(uid: uid, name: peer.name)
    }
}

/// 几条消息一条一行，最多 `notificationLines` 行，多的写还有几条
private func lines(_ texts: [String]) -> String {
    var shown = Array(texts.prefix(notificationLines))
    if texts.count > notificationLines { shown.append("还有 \(texts.count - notificationLines) 条") }
    return shown.joined(separator: "\n")
}

/// 一条消息在通知里的一行：谁（系统通知没有人），做了什么（私信没有），内容（没有或还没取到时为 nil）
private struct Line {
    let who: SiteUser?
    let doing: String?
    let text: String?

    /// 名字后面的部分
    var withoutName: String {
        [doing, text].compactMap { $0 }.joined(separator: "：")
    }

    /// 带上名字的一行
    var withName: String {
        guard let who else { return withoutName }
        let name = nameOrUid(who.name, who.uid)
        return doing != nil ? "\(name) \(withoutName)" : "\(name)：\(text ?? "")"
    }
}

extension AlertItem {
    fileprivate var who: SiteUser? {
        switch self {
        case .message(let peer, _): peer
        case .notice(.comment(let notice)): notice.user
        case .notice(.system(let notice)):
            switch notice.kind {
            case .commentReacted(let user, _, _), .postReacted(let user, _, _, _), .newPost(let user, _): user
            case .other: nil
            }
        }
    }

    fileprivate func describe(_ contents: FloorContents) -> Line {
        switch self {
        case .message(let peer, let message):
            return Line(who: peer, doing: nil, text: oneLine(NodeSeek.plainText(message.blocks)))
        case .notice(.comment(let notice)):
            return Line(who: notice.user, doing: contents.relation(notice).label, text: contents[notice.floor].snippet.flatMap { oneLine(NodeSeek.plainText($0)) })
        case .notice(.system(let notice)):
            switch notice.kind {
            case .commentReacted(let user, let reaction, let floor):
                return Line(who: user, doing: reaction.onComment, text: contents[floor].snippet.flatMap { oneLine(NodeSeek.plainText($0)) })
            case .postReacted(let user, let reaction, _, let title):
                return Line(who: user, doing: reaction.onPost, text: title)
            case .newPost(let user, let postId):
                return Line(who: user, doing: newPostLabel, text: contents[FloorRef(postId: postId, floor: 0)].snippet?.title)
            case .other(let blocks):
                return Line(who: nil, doing: nil, text: oneLine(NodeSeek.plainText(blocks)))
            }
        }
    }
}

/// 通知里一行放不下换行，换行换成空格；空的当作没有
private func oneLine(_ text: String) -> String? {
    let joined = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ").trimmingCharacters(in: .whitespaces)
    return joined.isEmpty ? nil : joined
}
