import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let titleTop: CGFloat = 8
private let titleMetaGap: CGFloat = 10
private let sealSize: CGFloat = 62
private let sealTop: CGFloat = 10
private let sealEnd: CGFloat = 12
private let sealOuterLine: CGFloat = 2
private let sealInnerLine: CGFloat = 1
private let sealRingGap: CGFloat = 3
private let sealTilt: Double = -16
/// 精品帖的标题右边给印章让出的地方，从屏幕右边算
private let sealRoom: CGFloat = 72

/// 标题区：标题，下面是分区、精品只读等级标记和计数；精品帖右上方盖一枚印章
struct PostTitleView: View {
    let info: PostTitleInfo

    var body: some View {
        PostTitleLayout(sealed: info.award) {
            TitleOrBone(title: info.title)
        } meta: {
            if let name = info.categoryName { Tag(name) }
            PostMarks(award: info.award, locked: info.locked, readLimit: info.readLimit)
            if let views = info.views { MetaCount.views(views) }
            if let comments = info.comments { MetaCount.comments(comments) }
            MetaCount.collections(info.collections)
        }
    }
}

/// 标题区的占位：分区和计数还没取到。标题从列表点进来时已经知道，直接显示；点链接进来时还不知道（为 nil），也是灰块
struct PostTitleBone: View {
    let title: String?

    var body: some View {
        PostTitleLayout(sealed: false) {
            TitleOrBone(title: title)
        } meta: {
            TagBone(width: 30)
            TextBone(.bodySmall).frame(width: 40)
            TextBone(.bodySmall).frame(width: 30)
            TextBone(.bodySmall).frame(width: 26)
        }
    }
}

/// 标题区的排版：标题，下面一行分区、标记和计数，放不下时换行；sealed 为 true 时右上方盖一枚精品印章，标题右边给它让出地方
private struct PostTitleLayout<Title: View, Meta: View>: View {
    let sealed: Bool
    @ViewBuilder let title: Title
    @ViewBuilder let meta: Meta

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: titleMetaGap) {
                title
                    .padding(.trailing, sealed ? sealRoom - 16 : 0)
                    .frame(minHeight: sealed ? sealTop + sealSize - titleTop - titleMetaGap : nil, alignment: .topLeading)
                FlowLayout(spacing: 12, lineSpacing: 8) { meta }
            }
            .padding(.horizontal, 16)
            .padding(.top, titleTop)
            .frame(maxWidth: .infinity, alignment: .leading)
            if sealed {
                AwardSeal().padding(.top, sealTop).padding(.trailing, sealEnd)
            }
        }
    }
}

/// 精品帖标题旁的印章：斜着的圆形双线框，里面写"精品"，带一点透明。下面已经有"精品"标签，读屏时跳过它
private struct AwardSeal: View {
    var body: some View {
        ZStack {
            Circle().strokeBorder(Theme.awardSeal, lineWidth: sealOuterLine)
            Circle().strokeBorder(Theme.awardSeal, lineWidth: sealInnerLine).padding(sealOuterLine + sealRingGap)
            Text("精品").textStyle(.seal).foregroundStyle(Theme.awardSeal)
        }
        .frame(width: sealSize, height: sealSize)
        .rotationEffect(.degrees(sealTilt))
        .accessibilityHidden(true)
    }
}

/// 帖子标题，还不知道（为 nil）时是两行灰块，第二行一半长
private struct TitleOrBone: View {
    let title: String?

    var body: some View {
        if let title {
            Text(title).textStyle(.headlineSmall)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                TextBone(.headlineSmall)
                TextBone(.headlineSmall).widthFraction(0.5)
            }
        }
    }
}
