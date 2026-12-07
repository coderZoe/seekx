import SeekXUI
import SwiftUI

private let doneIcon: CGFloat = 14

/// 表单里一组输入框上面的小标题，和输入框左边对齐
struct FormCaption: View {
    let text: String

    var body: some View {
        Text(text)
            .textStyle(.bodySmall)
            .foregroundStyle(Theme.onSurfaceVariant)
            .padding(.leading, 4)
            .padding(.bottom, 8)
    }
}

/// 表单里交不了的原因，红色小字
struct ErrorText: View {
    let message: String

    var body: some View {
        Text(message)
            .textStyle(.bodySmall)
            .foregroundStyle(Theme.destructive)
            .padding(.leading, 4)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 表单里的一行字，按先后取一个：没做成时是红字的原因，做成了是绿勾灰字，再没有时是灰字的说明 note，都没有时收起
struct FormResult: View {
    let error: String?
    let done: String?
    var note: String?

    var body: some View {
        Group {
            if let error {
                ErrorText(message: error)
            } else if let done {
                HStack(alignment: .top, spacing: 4) {
                    Image(icon: .checkCircle).sized(doneIcon).foregroundStyle(Theme.gained).padding(.top, 1)
                    Text(done).textStyle(.bodySmall).foregroundStyle(Theme.onSurfaceVariant)
                }
                .padding(.leading, 4)
                .padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let note {
                Text(note)
                    .textStyle(.bodySmall)
                    .foregroundStyle(Theme.onSurfaceVariant)
                    .padding(.leading, 4)
                    .padding(.top, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: error ?? done ?? note)
    }
}

/// 表单最下面整行宽的主按钮，working 时转圈、点了没反应，不能点（`.disabled`）时换成不能点的颜色
struct PrimaryButton: View {
    let text: String
    var working = false
    let action: () -> Void

    init(_ text: String, working: Bool = false, action: @escaping () -> Void) {
        self.text = text
        self.working = working
        self.action = action
    }

    var body: some View {
        CapsuleButton(text, size: .large, look: .solid, busy: working, fills: true, action: action)
    }
}

/// 显示绑定的邮箱时打码：@ 前面只露头两个字，其余换成三个星号，@ 和后面照原样；前半段再长，打码后也一样长
func maskedEmail(_ address: String) -> String {
    let at = address.lastIndex(of: "@") ?? address.endIndex
    let head = address[..<at].prefix(2)
    return head + "***" + address[at...]
}
