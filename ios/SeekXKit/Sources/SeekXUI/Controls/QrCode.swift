import CoreImage
import SwiftUI

/// 二维码四周的白边，扫码要靠它认出码的边界
private let quietZone: CGFloat = 10
private let qrRadius: CGFloat = 12

/// 把 text 编成二维码画出来（纠错等级 M），size 是含白边的边长；黑块拼成一条路径一起画。扫码的软件按白底黑块认，深色模式下也不换
public struct QrCode: View {
    private let modules: [[Bool]]
    private let size: CGFloat

    public init(_ text: String, size: CGFloat) {
        self.modules = QrMatrix.encode(text)
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvas in
            guard let count = modules.first?.count, count > 0 else { return }
            let cell = canvas.width / CGFloat(count)
            var dark = Path()
            for (y, row) in modules.enumerated() {
                for (x, on) in row.enumerated() where on {
                    dark.addRect(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell))
                }
            }
            context.fill(dark, with: .color(Theme.qrModule.color(in: context.environment)))
        }
        .padding(quietZone)
        .frame(width: size, height: size)
        .background(Theme.qrBackground, in: RoundedRectangle(cornerRadius: qrRadius))
    }
}

/// 用系统的二维码生成器编码，读出每一格是黑是白；系统生成的图四周带着一格白边，去掉，白边由界面自己留
private enum QrMatrix {
    static func encode(_ text: String) -> [[Bool]] {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return [] }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let image = filter.outputImage else { return [] }
        let width = Int(image.extent.width), height = Int(image.extent.height)
        var pixels = [UInt8](repeating: 255, count: width * height)
        CIContext().render(image, toBitmap: &pixels, rowBytes: width, bounds: image.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
        let rows = (0..<height).map { y in (0..<width).map { x in pixels[y * width + x] < 128 } }
        return trimmed(rows)
    }

    /// 去掉四周全白的行和列
    private static func trimmed(_ rows: [[Bool]]) -> [[Bool]] {
        let kept = rows.indices.filter { rows[$0].contains(true) }
        guard let top = kept.first, let bottom = kept.last else { return [] }
        let columns = rows[0].indices.filter { x in rows.contains { $0[x] } }
        guard let left = columns.first, let right = columns.last else { return [] }
        return rows[top...bottom].map { Array($0[left...right]) }
    }
}
