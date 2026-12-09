import Observation
import SeekXCore
import SeekXUI
import SwiftUI

/// 写的是哪种内容
public enum EditorKind: Sendable {
    /// 帖子和回复
    case post
    /// 用户主页的说明，和网页一样是不带插件的 Markdown；工具栏和私信一样，没有表情
    case readme

    /// 没写字时框里的提示，网页输入框里的原话
    var placeholder: String {
        switch self {
        case .post: "鼓励友善发言，禁止人身攻击"
        case .readme: "用户主页中显示；\n支持markdown"
        }
    }

    /// 有没有提示块、折叠和插入工具
    var postSyntax: Bool { self == .post }

    /// 工具栏有没有表情
    var stickers: Bool { self == .post }

    var submitLabel: String {
        switch self {
        case .post: "发送"
        case .readme: "保存"
        }
    }

    var submitIcon: Image {
        switch self {
        case .post: Image(icon: .send)
        case .readme: Image(icon: .check)
        }
    }

    /// 预览按哪套 Markdown 规则：写的文字和写在哪个帖子里
    func preview(_ markdown: String, postId: Int?) -> [Block] {
        switch self {
        case .post: NodeSeek.previewBlocks(markdown, postId: postId)
        case .readme: NodeSeek.readmeBlocks(markdown)
        }
    }
}

/// 一次编辑：标题、输入的文字、写在哪个帖子里（发新帖时为 nil）、名字对应的 uid（回复和引用的头像用）、写的哪种内容
@MainActor
public struct EditorSession: Identifiable {
    public let id = UUID()
    public let title: String
    public let text: EditorBuffer
    public let postId: Int?
    public let people: [String: Int]
    public let kind: EditorKind

    public init(title: String, text: EditorBuffer, postId: Int?, people: [String: Int] = [:], kind: EditorKind = .post) {
        self.title = title
        self.text = text
        self.postId = postId
        self.people = people
        self.kind = kind
    }
}
