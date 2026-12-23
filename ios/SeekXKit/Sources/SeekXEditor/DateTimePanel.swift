import SeekXUI
import SwiftUI

/// 选日期和时间的底部面板：标题，系统的滚轮（年月日、时分），下面是"完成"；点外面或往下拖是不改
struct DateTimePanel: View {
    let title: String
    let onDone: (Date) -> Void
    @State private var chosen: Date
    @EnvironmentObject private var modal: ModalPresentation

    init(title: String, initial: Date, onDone: @escaping (Date) -> Void) {
        self.title = title
        self.onDone = onDone
        _chosen = State(initialValue: initial)
    }

    var body: some View {
        BottomPanel {
            VStack(spacing: 8) {
                Text(title).textStyle(.titleMedium).foregroundStyle(Theme.onSurface)
                DatePicker(title, selection: $chosen, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                CapsuleButton("完成", size: .large, look: .solid, fills: true) {
                    onDone(chosen)
                    modal.dismiss()
                }
            }
        }
    }
}
