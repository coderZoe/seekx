import Foundation

/// 编辑器里的一个表情：code 是写进正文的短代码，站点把它显示成图片
public struct EditorSticker: Hashable, Sendable {
    public let code: String
    public let url: String
}

public struct StickerGroup: Hashable, Sendable {
    public let name: String
    public let stickers: [EditorSticker]
}

/// 站点编辑器的表情，列表照抄网页编辑器脚本，短代码是组名加去掉扩展名的文件名；Fluent 一组是带透明背景的视频，表情面板里显示同名的静态 png
enum Stickers {
    private static let stickerPath = "\(NodeSeek.baseUrl)/static/image/sticker"
    /// 视频表情的静态图，网页的表情面板就用它
    private static let stillExtension = "png"
    /// 视频表情的视频，网页正文里播放它
    private static let videoExtension = "webm"
    /// 视频表情给 Safari 的视频：和 webm 同名，HEVC 编码，带透明背景
    private static let appleVideoExtension = "mov"
    /// :br: 是站点定义的换行
    private static let lineBreak = "br"

    private struct Group {
        let key: String
        let name: String
        let files: [String]
        var video = false
    }

    private static let videoSource = UTF16Regex("^(" + NSRegularExpression.escapedPattern(for: stickerPath) + "/[a-z]+/\\d+)\\.(webm|mov)$")

    private static let groups: [Group] = [
        Group(key: "ac", name: "AC娘", files: numbered(1...54, 2, "png") + numbered(1001...1040, 4, "png") + numbered(2001...2055, 4, "png")),
        Group(key: "yct", name: "洋葱头", files: numbered(1...22, 3, "gif")),
        Group(key: "xhj", name: "小黄鸡", files: [
            "001.png", "002.png", "003.png", "004.gif", "005.png", "006.png", "007.png", "008.gif", "009.gif", "010.gif",
            "011.png", "012.gif", "013.gif", "014.gif", "015.gif", "016.gif", "017.gif", "018.gif", "019.gif", "020.gif",
            "021.gif", "022.png", "023.gif", "024.png", "025.png", "026.gif", "027.gif", "028.gif", "029.gif", "030.gif",
            "031.png", "032.png",
        ]),
        Group(key: "emoji", name: "Fluent", files: numbered(0...48, 2, nil), video: true),
    ]

    /// 短代码到所在的组和文件
    private static let byName: [String: (group: Group, file: String)] = {
        var map: [String: (group: Group, file: String)] = [:]
        for group in groups {
            for file in group.files { map[group.key + baseName(file)] = (group, file) }
        }
        return map
    }()

    /// 表情插入正文的写法，两边留空格，和网页一致
    static func snippet(_ sticker: EditorSticker) -> String { " \(sticker.code) " }

    static let pickable: [StickerGroup] = groups.map { group in
        StickerGroup(name: group.name, stickers: group.files.map { EditorSticker(code: ":\(group.key)\(baseName($0)):", url: url(group, $0)) })
    }

    /// 短代码 :name: 显示成什么，不是表情时为 nil
    static func inline(_ name: String) -> Inline? {
        if name == lineBreak { return .lineBreak }
        guard let (group, file) = byName[name] else { return nil }
        if !group.video { return .sticker(Sticker(url: url(group, file), code: ":\(name):")) }
        let base = "\(stickerPath)/\(group.key)/\(file)"
        return .sticker(Sticker(url: "\(base).\(videoExtension)", code: ":\(name):", still: "\(base).\(stillExtension)"))
    }

    /// 正文里的视频表情，sources 是它的视频地址，不是站点表情时为 nil
    static func video(_ sources: [String]) -> Sticker? {
        guard let base = sources.lazy.compactMap({ videoSource.wholeMatch(in: $0)?.group(1) }).first else { return nil }
        return Sticker(url: "\(base).\(videoExtension)", code: codeOf(base), still: "\(base).\(stillExtension)")
    }

    /// 视频表情 url 给苹果系统的同名 mov，url 不是 webm 时为 nil
    static func appleVideo(_ url: String) -> String? {
        guard url.hasSuffix(".\(videoExtension)") else { return nil }
        return String(url.dropLast(videoExtension.count)) + appleVideoExtension
    }

    /// 是不是站点表情的地址，图片和视频表情都算
    static func isStickerUrl(_ url: String) -> Bool { url.hasPrefix("\(stickerPath)/") }

    /// 正文里的表情图片
    static func image(_ url: String) -> Sticker { Sticker(url: url, code: codeOf(url)) }

    /// 表情地址对应的短代码：地址是组名加文件名，短代码是组名加去掉扩展名的文件名；不是站点的表情时为 nil
    private static func codeOf(_ url: String) -> String? {
        let parts = url.trimmingPrefix("\(stickerPath)/").split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { return nil }
        let name = parts[0] + baseName(parts[1])
        return byName[name] == nil ? nil : ":\(name):"
    }

    /// 视频表情的文件名没有扩展名，用它的静态图
    private static func url(_ group: Group, _ file: String) -> String {
        let name = group.video ? "\(file).\(stillExtension)" : file
        return "\(stickerPath)/\(group.key)/\(name)"
    }

    /// 去掉扩展名的文件名
    private static func baseName(_ file: String) -> String { String(file.prefix { $0 != "." }) }

    private static func numbered(_ range: ClosedRange<Int>, _ digits: Int, _ ext: String?) -> [String] {
        range.map { String(repeating: "0", count: max(0, digits - String($0).count)) + String($0) + (ext.map { ".\($0)" } ?? "") }
    }
}
