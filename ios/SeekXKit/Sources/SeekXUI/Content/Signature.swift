import SeekXCore
import SwiftUI

/// 签名最多显示几行，多出来的裁掉，和网页一样不让签名喧宾夺主
private let signatureLines = 2
private let signatureDash: CGFloat = 3

/// 楼层正文下面的签名，照网页：上面一道通栏虚线，淡色小字，最多 `signatureLines` 行、多出来的直接裁掉，链接能点，能选字
public struct Signature: View {
    private let inlines: [Inline]
    private let context: ContentContext

    public init(_ inlines: [Inline], context: ContentContext) {
        self.inlines = inlines
        self.context = context
    }

    public var body: some View {
        RichText(inlines, style: .signature, context: context, maxLines: signatureLines, clipsOverflow: true, linkColor: Theme.signatureLink)
            .environment(\.contentTextColor, Theme.signatureText)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) {
                Line()
                    .stroke(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [signatureDash, signatureDash]))
                    .frame(height: 1)
            }
            .padding(.top, 10)
    }
}

/// 一道横线，画在给的高度的正中间
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}
