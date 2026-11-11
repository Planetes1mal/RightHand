import AppKit
import SwiftUI

/// 用原生输入框取得实际的编辑时机，保留中文输入法和系统文本编辑行为。
struct NewItemNameField: NSViewRepresentable {
    @Binding var text: String
    let initialSelection: NSRange
    let onSubmit: () -> Void

    func makeNSView(context: Context) -> FilenameTextField {
        let field = FilenameTextField(string: text)
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.font = .preferredFont(forTextStyle: .body)
        field.placeholderString = localized("名称")
        field.setAccessibilityLabel(localized("名称"))
        field.initialSelection = initialSelection
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: FilenameTextField, context: Context) {
        context.coordinator.parent = self
        // 输入法组合文字期间，不能用绑定值覆盖正在编辑的内容。
        if field.currentEditor() == nil, field.stringValue != text {
            field.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NewItemNameField

        init(parent: NewItemNameField) {
            self.parent = parent
        }

        func controlTextDidBeginEditing(_ notification: Notification) {
            guard let field = notification.object as? FilenameTextField else { return }
            // selectText 会在开始编辑后全选文字，等这次事件完成再设置基本名选区。
            DispatchQueue.main.async { [weak field] in
                field?.selectInitialNameIfNeeded()
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard commandSelector == #selector(NSResponder.insertNewline(_:)) else { return false }
            // 有组合文字时，回车先交给输入法确认候选。
            guard !textView.hasMarkedText() else { return false }
            parent.onSubmit()
            return true
        }
    }
}

final class FilenameTextField: NSTextField {
    var initialSelection = NSRange(location: 0, length: 0)
    private var hasSelectedInitialName = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowDidBecomeKey(_:)), name: NSWindow.didBecomeKeyNotification, object: window
        )
        if window.isKeyWindow { focusWhenMounted() }
    }

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        focusWhenMounted()
    }

    private func focusWhenMounted() {
        // 等窗口的 key 事件和视图挂载完成；不依赖固定延时或 SwiftUI 的 task 顺序。
        DispatchQueue.main.async { [weak self] in
            guard let self, !hasSelectedInitialName, let window, window.isKeyWindow else { return }
            selectText(nil)
            selectInitialNameIfNeeded()
        }
    }

    func selectInitialNameIfNeeded() {
        guard !hasSelectedInitialName, let editor = currentEditor() else { return }
        editor.selectedRange = initialSelection
        hasSelectedInitialName = true
    }
}
