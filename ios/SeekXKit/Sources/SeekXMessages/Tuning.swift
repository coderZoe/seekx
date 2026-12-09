import Foundation

/* 消息模块的可调参数 */

/// 对话里和上一条隔了这么久的消息上面写一次时间，连着聊的几条不重复写。和小红书一样按 5 分钟算
let chatTimeGap: TimeInterval = 5 * 60

/// 后台查新消息最早隔多久一次，和 Android 的 15 分钟一样；iOS 真正什么时候运行由系统按用户的使用习惯定，通常比这更久
let backgroundCheckInterval: TimeInterval = 15 * 60
