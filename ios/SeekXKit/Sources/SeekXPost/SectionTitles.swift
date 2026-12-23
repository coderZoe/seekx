import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

private let sectionBand: CGFloat = 8
private let flameSize: CGFloat = 17

/// 热门回复的小标题：火焰图标加文字，都用热门的颜色
struct HotTitle: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(decorative: "flame", bundle: .module).resizable().scaledToFit().frame(width: flameSize, height: flameSize)
            Text("热门回复").textStyle(.titleMedium)
        }
        .foregroundStyle(Theme.tangerineAccent)
        .sectionTitlePadding()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 楼层列表上面的小标题，上面一道色带和前面隔开，后面跟回复数（不知道时不写）
struct AllTitle: View {
    let text: String
    let count: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.sectionBand).frame(height: sectionBand)
            HStack(spacing: 6) {
                Text(text).textStyle(.titleMedium)
                if let count {
                    Text(verbatim: "\(count)").textStyle(.bodySmall).foregroundStyle(Theme.outline)
                }
            }
            .sectionTitlePadding()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

extension View {
    fileprivate func sectionTitlePadding() -> some View {
        padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
