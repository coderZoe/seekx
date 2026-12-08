import SeekXCore
import SwiftUI

private let authorAvatar: CGFloat = 18

/// 一个帖子的摘要：最多两行的标题，下面一行是作者、分区、阅读等级和 time；标题和作者名里的 highlight 标成主题色
public struct PostBrief: View {
    private let title: String
    private let authorUid: Int?
    private let authorName: String?
    private let category: String?
    private let readLimit: ReadLimit?
    private let time: String?
    private let highlight: String

    public init(title: String, authorUid: Int?, authorName: String?, category: String?, readLimit: ReadLimit?, time: String?, highlight: String = "") {
        self.title = title
        self.authorUid = authorUid
        self.authorName = authorName
        self.category = category
        self.readLimit = readLimit
        self.time = time
        self.highlight = highlight
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(highlighted(title, highlight))
                .textStyle(.bodyLarge)
                .fontWeight(.medium)
                .foregroundStyle(Theme.onSurface)
                .lineLimit(2)
            if let time {
                SplitRow {
                    labels
                    MetaText(time)
                }
            } else {
                labels
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 作者（头像和名字，不知道是谁时没有）、分区、阅读等级；放不下时先压窄名字
    private var labels: some View {
        HStack(spacing: 6) {
            let author = nameOrUid(authorName, authorUid)
            if !author.isEmpty {
                Avatar(uid: authorUid, size: authorAvatar)
                Text(highlighted(author, highlight))
                    .textStyle(.labelMedium)
                    .foregroundStyle(Theme.onSurface)
                    .lineLimit(1)
            }
            if let category { Tag(category).fixedSize() }
            if let readLimit { ReadLimitTag(readLimit).fixedSize() }
        }
    }
}

/// text 里和 query 一样的字（不分大小写）都标成主题色
private func highlighted(_ text: String, _ query: String) -> AttributedString {
    var marked = AttributedString(text)
    guard !query.isEmpty else { return marked }
    var from = marked.startIndex
    while let range = marked[from...].range(of: query, options: .caseInsensitive) {
        marked[range].foregroundColor = Theme.primary.color
        from = range.upperBound
    }
    return marked
}
