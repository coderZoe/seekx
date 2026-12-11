import Combine
import Foundation
import SeekXCore
import UIKit

/// 编辑框里的字和选中范围，位置按 UTF-16 算。文字框在界面上时由文字框改：打字、输入法、撤销都按系统的来，
/// 工具栏的改写也交给文字框只替换改动的那一段，撤销记录按一次小改动算；文字框不在界面上时直接改这里。onChange 在字变了以后调（草稿随写随存）
public final class EditorBuffer: ObservableObject {
    @Published public private(set) var text: String
    /// 选中范围：光标一动就变，界面上没有要跟着它重画的，不发通知
    public private(set) var selection: NSRange
    /// 撤销、重做现在能不能按
    let undoState = UndoState()

    weak var view: EditorTextView?
    var onChange: (() -> Void)?

    public init(_ text: String = "") {
        self.text = text
        selection = NSRange(location: (text as NSString).length, length: 0)
    }

    /// 换成 text，光标放在末尾
    public func setText(_ text: String) {
        let end = NSRange(location: (text as NSString).length, length: 0)
        if let view {
            view.show(text)
            view.selectedRange = end
        }
        self.text = text
        selection = end
        onChange?()
    }

    /// 在光标处插入一段内容，选中了字时换掉选中的
    public func insert(_ snippet: String) {
        replace(with: NodeSeek.insert(current, snippet))
    }

    /// 按网页编辑器的规则改写
    func apply(_ format: Format) {
        replace(with: NodeSeek.format(current, format))
    }

    /// 插入一个提示块，kind 是类型、fold 是能不能折叠
    func insertAlert(_ kind: AlertKind, fold: AlertFold) {
        replace(with: NodeSeek.alert(current, kind: kind, fold: fold))
    }

    func clear() {
        replace(with: EditorText(text: "", start: 0, end: 0))
    }

    func undo() {
        view?.undoManager?.undo()
    }

    func redo() {
        view?.undoManager?.redo()
    }

    /// 文字框里的字、选中范围或撤销记录变了
    func syncFromView(_ view: UITextView) {
        let now = view.text ?? ""
        if now != text {
            text = now
            onChange?()
        }
        if view.selectedRange != selection { selection = view.selectedRange }
        syncUndo(view)
    }

    func syncUndo(_ view: UITextView) {
        let manager = view.undoManager
        if undoState.canUndo != (manager?.canUndo ?? false) { undoState.canUndo = manager?.canUndo ?? false }
        if undoState.canRedo != (manager?.canRedo ?? false) { undoState.canRedo = manager?.canRedo ?? false }
    }

    private var current: EditorText {
        EditorText(text: text, start: selection.location, end: NSMaxRange(selection))
    }

    /// 换成 next：文字框在时只替换前后相同部分中间的那一段，再选中 next 的选中范围
    private func replace(with next: EditorText) {
        guard let view else {
            text = next.text
            selection = next.selection
            onChange?()
            return
        }
        let old = text as NSString
        let new = next.text as NSString
        let (range, replacement) = changedPart(old, new)
        if let start = view.position(from: view.beginningOfDocument, offset: range.location),
           let end = view.position(from: start, offset: range.length),
           let textRange = view.textRange(from: start, to: end) {
            view.replace(textRange, withText: replacement)
        } else {
            view.text = next.text
        }
        view.selectedRange = next.selection
        syncFromView(view)
    }
}

/// old 变成 new 时改动的那一段：old 里要换掉的范围和换成的字，前后都去掉相同的部分；不从一个表情这类两个码元的字中间切开
private func changedPart(_ old: NSString, _ new: NSString) -> (NSRange, String) {
    let shorter = min(old.length, new.length)
    var prefix = 0
    while prefix < shorter, old.character(at: prefix) == new.character(at: prefix) { prefix += 1 }
    if prefix > 0, UTF16.isLeadSurrogate(old.character(at: prefix - 1)) { prefix -= 1 }
    var suffix = 0
    while suffix < shorter - prefix, old.character(at: old.length - 1 - suffix) == new.character(at: new.length - 1 - suffix) { suffix += 1 }
    if suffix > 0, UTF16.isTrailSurrogate(old.character(at: old.length - suffix)) { suffix -= 1 }
    let range = NSRange(location: prefix, length: old.length - suffix - prefix)
    return (range, new.substring(with: NSRange(location: prefix, length: new.length - suffix - prefix)))
}

/// 撤销、重做现在能不能按：只在这两项变了时通知，工具栏盯着它，打字时工具栏不跟着重画
final class UndoState: ObservableObject {
    @Published fileprivate(set) var canUndo = false
    @Published fileprivate(set) var canRedo = false
}
