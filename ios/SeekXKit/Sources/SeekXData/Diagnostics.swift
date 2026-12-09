import Foundation
import os

/// 后台做的事没做成、又不用告诉用户时记一条日志：只记做什么、错误的种类和给用户看的那句说明，不记 Cookie、账号和内容
nonisolated public enum Diagnostics {
    private static let log = Logger(subsystem: "com.coderzoe.seekx", category: "data")

    public static func failed(_ what: String, _ error: Error) {
        log.warning("\(what, privacy: .public)没做成：\(String(describing: type(of: error)), privacy: .public)，\(error.userMessage, privacy: .public)")
    }

    /// 后台做的事被站点拒绝，reason 是站点的原话
    static func refused(_ what: String, _ reason: String) {
        log.warning("\(what, privacy: .public)被站点拒绝：\(reason, privacy: .public)")
    }

    /// 请求因为网络出错没做成：place 是哪个地址（`place(of:)`），cause 是出错的种类和原文；给用户看的仍然只是"网络连接异常"
    static func networkFailed(_ place: String, _ cause: String) {
        log.warning("网络出错：\(place, privacy: .public)，\(cause, privacy: .public)")
    }

    /// 地址里记进日志的部分：域名和路径，不带查询参数
    static func place(of url: URL) -> String {
        (url.host() ?? "") + url.path()
    }

    /// 站点嫌请求太快拒绝了一次，what 是为什么事发的请求，rate 是减速后每秒的名额
    static func rateLimited(_ what: String, _ rate: Double) {
        log.warning("站点限速拒绝了「\(what, privacy: .public)」的请求，名额降到每秒 \(rate) 个")
    }
}
