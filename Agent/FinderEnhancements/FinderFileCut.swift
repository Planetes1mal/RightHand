import AppKit
import ApplicationServices
import Carbon.HIToolbox
import RightHandKit

enum FinderKeyDisposition { case pass, consume, move }

final class FinderFileCut {
    private var cutChangeCount: Int?
    private var pending: Task<Void, Never>?

    func cancel() {
        pending?.cancel()
        pending = nil
        cutChangeCount = nil
    }

    func handle(code: Int64, flags: UInt64, isRepeat: Bool, finderPID: pid_t) -> FinderKeyDisposition {
        guard HotKey.Modifiers(eventFlags: flags) == .command else { return .pass }
        if code == kVK_ANSI_C {
            cancel()
            return .pass
        }
        guard code == kVK_ANSI_X || code == kVK_ANSI_V else { return .pass }
        let board = NSPasteboard.general
        if code == kVK_ANSI_V, pending != nil { return Self.fileViewHasFocus(pid: finderPID) ? .consume : .pass }
        if code == kVK_ANSI_V && cutChangeCount != board.changeCount {
            cancel()
            return .pass
        }
        guard Self.fileViewHasFocus(pid: finderPID) else { return .pass }
        if isRepeat { return .consume }
        if code == kVK_ANSI_V {
            cancel()
            return .move
        }

        cancel()
        let originalCount = board.changeCount
        pending = Task {
            defer { if !Task.isCancelled { pending = nil } }
            let permission = await FinderAutomation.checkInBackground(ask: false)
            guard !Task.isCancelled, NSWorkspace.shared.frontmostApplication?.processIdentifier == finderPID,
                  Self.fileViewHasFocus(pid: finderPID), board.changeCount == originalCount else { return }
            guard permission == .granted else {
                Notifier.post(title: localized("右手需要控制访达的权限"),
                              body: localized("请到「系统设置 → 隐私与安全性 → 自动化」里，允许「右手」控制「访达」。"))
                return
            }
            do {
                let paths = try FinderBridge.snapshot().selectedPaths
                guard !paths.isEmpty, board.changeCount == originalCount else { return }
                let urls = paths.map { NSURL(fileURLWithPath: $0) }
                board.clearContents()
                if board.writeObjects(urls) { cutChangeCount = board.changeCount }
            } catch {
                Notifier.post(title: localized("右手：读取访达选中的项目失败"), body: error.localizedDescription)
            }
        }
        return .consume
    }

    private static func fileViewHasFocus(pid: pid_t) -> Bool {
        let finder = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(finder, 0.1)
        guard let window = FinderWindow.element(finder, kAXFocusedWindowAttribute), FinderWindow.isBrowser(window),
              var item = FinderWindow.element(finder, kAXFocusedUIElementAttribute) else { return false }
        while true {
            let role = FinderWindow.value(item, kAXRoleAttribute) as? String
            if role == kAXTextFieldRole || role == kAXTextAreaRole || role == kAXComboBoxRole { return false }
            if role == kAXBrowserRole { return true }
            if let id = FinderWindow.value(item, kAXIdentifierAttribute) as? String,
               ["IconView", "ListView", "ColumnView", "GalleryView"].contains(id) { return true }
            guard role != kAXWindowRole, let parent = FinderWindow.element(item, kAXParentAttribute) else { return false }
            item = parent
        }
    }
}
