import Foundation
import SeekXCore
import SeekXData
import SeekXUI

/// 对话里的一行：一条消息，outgoing 不为 nil 时是我发出去、还没在对话里出现的；或者和上一条隔了一段时间，中间写一次时间
enum ChatRow: Identifiable, Equatable {
    case message(ChatMessage, outgoing: OutgoingMessage?)
    case time(String, beforeId: Int)

    var id: String {
        switch self {
        case .message(let message, _): "message-\(message.id)"
        case .time(_, let beforeId): "time-\(beforeId)"
        }
    }

    /// 是我刚发出去、还在发的那条
    var sending: Bool {
        if case .message(_, let outgoing?) = self { outgoing.state == .sending } else { false }
    }
}

/// 从旧到新的消息拆成对话的行：第一条上面，以及和上一条隔了 `chatTimeGap` 以上的消息上面，写一次时间
func chatRows(_ messages: [ChatMessage], _ outgoing: [OutgoingMessage]) -> [ChatRow] {
    var rows: [ChatRow] = []
    var last: Date?
    let all = messages.map { ($0, OutgoingMessage?.none) } + outgoing.map { ($0.message, Optional($0)) }
    for (message, pending) in all {
        if let time = message.time {
            if last.map({ time.timeIntervalSince($0) >= chatTimeGap }) ?? true {
                rows.append(.time(dayClockTime(time), beforeId: message.id))
            }
            last = time
        }
        rows.append(.message(message, outgoing: pending))
    }
    return rows
}
