import AppKit
import SwiftUI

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
