import Combine
import SeekXCore
import SeekXData
import SeekXUI
import SwiftUI

/// 邮箱验证码：填码的框和发码，发码交给 sendTo（过人机验证再让站点发），和网页一样发之前查邮箱像不像邮箱、过 60 秒才能再发。
/// 发码是表单的中间一步，结果写在验证码框下面（`EmailCodeNote`）：没发出去的原因，或者倒数期间的已经发送
final class EmailCode: ObservableObject {
    /// 填的验证码
    @Published var code = ""

    /// 还要过几秒才能再发，0 时可以发
    @Published private(set) var resendIn = 0

    /// 没发出去的原因，下次发码前一直留着
    @Published private(set) var error: String?

    /// 正在发
    @Published private(set) var sending = false

    private let sendTo: @MainActor (String) async throws -> Void
    private var countdown: Task<Void, Never>?

    init(sendTo: @escaping @MainActor (String) async throws -> Void) {
        self.sendTo = sendTo
    }

    /// 刚发出去、还在倒数时验证码框下面写的网页原话
    var sent: String? { resendIn > 0 ? NodeSeek.emailCodeSent : nil }

    /// 照网页先查 address 像不像邮箱，再把验证码发过去
    func send(_ address: String) {
        guard resendIn == 0, !sending else { return }
        error = NodeSeek.emailAddressProblem(address)
        guard error == nil else { return }
        sending = true
        Task { [weak self, sendTo] in
            do {
                try await sendTo(address)
                self?.countDown()
            } catch {
                self?.error = error.userMessage
            }
            self?.sending = false
        }
    }

    /// 换到别的步骤时清掉填的验证码和没发出去的原因，倒数照常
    func clear() {
        code = ""
        error = nil
    }

    /// 倒数到能再发的那一刻，每秒照时钟算还剩几秒：用户去邮箱看验证码时系统会停住 app，回来马上是对的
    private func countDown() {
        countdown?.cancel()
        let end = ContinuousClock.now + .seconds(NodeSeek.emailCodeIntervalSeconds)
        countdown = Task { [weak self] in
            while !Task.isCancelled {
                let left = Int((ContinuousClock.now.duration(to: end) / .seconds(1)).rounded(.up))
                self?.resendIn = max(left, 0)
                if left <= 0 { return }
                try? await Task.sleep(until: end - .seconds(left - 1), clock: .continuous)
            }
        }
    }

    isolated deinit {
        countdown?.cancel()
    }
}

/// 填邮箱验证码的框，右边是发码的按钮，下面是发码的结果；note 是还没有结果时下面写的说明
struct EmailCodeField: View {
    @ObservedObject var code: EmailCode
    let onSend: () -> Void
    var note: String?

    var body: some View {
        VStack(spacing: 0) {
            FormField(text: $code.code, placeholder: "验证码") {
                EmailCodeSendButton(code: code, onSend: onSend)
            }
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            EmailCodeNote(code: code, note: note)
        }
    }
}

/// 验证码框下面的一行：没发出去的原因，倒数期间的已经发送，都没有时写 note
struct EmailCodeNote: View {
    @ObservedObject var code: EmailCode
    var note: String?

    var body: some View {
        FormResult(error: code.error, done: code.sent, note: note)
    }
}

/// 发码的按钮："发送验证码"，发出后倒数"重新发送(Ns)"
struct EmailCodeSendButton: View {
    @ObservedObject var code: EmailCode
    let onSend: () -> Void

    var body: some View {
        PlainTextButton(code.resendIn > 0 ? "重新发送(\(code.resendIn)s)" : "发送验证码", busy: code.sending, action: onSend)
            .disabled(code.resendIn > 0)
    }
}
