import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 列表末尾的状态下面留的空，最后一层不贴着屏幕底边，也不被底部的楼层胶囊挡住
private let listEndSpace: CGFloat = 96

/// 第一次加载时画的占位楼层，每层几行正文、每行多长，屏幕放不下的不画
private let floorBones: [[CGFloat]] = [
    [1, 1, 1, 0.62],
    [1, 0.78],
    [1, 0.4],
    [1, 1, 0.55],
    [0.7],
    [1, 0.86],
]

/// 列表末尾：加载中、失败，或者到底了。点"已经到底了"重新取最后一页，看有没有新回复。
/// 只看楼主时往后找写正在找第几页，停下了写后面还有几页没找和"继续找"
struct EndStatus: View {
    @ObservedObject var feed: PostFeed
    @ObservedObject var onlyOp: OnlyOp

    var body: some View {
        let content = feed.content
        Group {
            if let error = feed.error {
                ListNote(error.message, action: error.gone ? nil : "重试", perform: feed.retry)
            } else if feed.loading, onlyOp.on {
                ProgressNote("正在往后找楼主的回复（第 \(content.lastPage + 1) / \(content.pageCount) 页）")
            } else if feed.loading {
                ListLoading()
            } else if onlyOp.paused {
                ListNote("后面 \(content.pageCount - content.lastPage) 页还没找", action: "继续找", perform: onlyOp.searchOn)
            } else if !content.hasMoreAfter {
                ListEnd("已经到底了", action: feed.reloadEnd)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, listEndSpace)
    }
}

/// 列表最上面：前面还有页时显示正在加载，没取到时写原因、能重试
struct PreviousStatus: View {
    @ObservedObject var feed: PostFeed

    var body: some View {
        Group {
            if let error = feed.previousError {
                ListNote(error.message, action: error.gone ? nil : "重试", perform: feed.retryPrevious)
            } else {
                ListLoading()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
    }
}

/// 还没有内容时占满页面的状态：正在取时是楼层的占位，帖子不存在时只能返回，网络出错时可以重试。
/// opensAtStart 是从第 1 页打开，占位里画标题区；title 是打开前已经知道的标题
struct PageStatus: View {
    @ObservedObject var feed: PostFeed
    let title: String?
    let opensAtStart: Bool
    /// 登录着：占位的楼层底部画上引用和回复两个按钮
    let withActions: Bool
    let onBack: () -> Void

    var body: some View {
        if let error = feed.error, error.gone {
            StatusView(icon: Image(icon: .delete), title: "帖子不存在", detail: "可能已被删除，或者你没有查看权限", action: StatusAction("返回", action: onBack))
        } else if let error = feed.error {
            StatusView(icon: Image(icon: .warning), title: "加载失败", detail: error.message, action: StatusAction("重试", action: feed.retry))
        } else if feed.loading {
            Skeleton {
                VStack(spacing: 0) {
                    if opensAtStart { PostTitleBone(title: title) }
                    FloorBones(withActions: withActions)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
                .accessibilityHidden(true)
            }
        }
    }
}

/// 几层楼的占位，每层几行正文、每行多长照 `floorBones`
struct FloorBones: View {
    let withActions: Bool

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(floorBones.enumerated()), id: \.offset) { _, lines in
                FloorBone(lines: lines, withActions: withActions)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 一层楼的占位：头部、几行正文、底部按钮，和真的楼层用同样的排版，下面是分隔线。lines 是每行正文的长度占一行的几成，
/// withActions 是登录着、楼层底部还有引用和回复两个按钮
private struct FloorBone: View {
    let lines: [CGFloat]
    let withActions: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                FloorHeadBone()
                ForEach(Array(lines.enumerated()), id: \.offset) { _, share in
                    TextBone(.bodyMedium).widthFraction(share)
                }
                FloorFootBone(withActions: withActions)
            }
            .padding(.horizontal, 16)
            FloorDivider()
        }
    }
}
