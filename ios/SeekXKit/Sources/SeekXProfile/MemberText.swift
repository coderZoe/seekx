import Foundation
import SeekXCore

/// 加入了多少天，加入那天算第 1 天；站点没给加入时间时为 nil
func joinedText(_ member: Member) -> String? {
    guard let joined = member.joinedAt else { return nil }
    return "加入 \(Int(Date.now.timeIntervalSince(joined) / 86_400) + 1) 天"
}
