import AppKit
import Carbon
import ApplicationServices

enum FinderNavigationOpen {
    private struct Failure: LocalizedError {
        var errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func focus(_ window: AXUIElement, tab: AXUIElement?) async throws {
        guard let finder = FinderWindow.application else { throw Failure(localized("请在系统设置中允许右手使用辅助功能。")) }
        let initial = FinderWindow.tabs(of: window)
        let selectedIndex = tab.flatMap { initial.all.firstIndex(of: $0) }
        if tab != nil && selectedIndex == nil { throw Failure(localized("这个访达标签页已经不可用。")) }
        if FinderWindow.value(window, kAXMinimizedAttribute) as? Bool == true {
            _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        finder.activate()
        guard AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success else {
            throw Failure(localized("这个访达窗口已经不可用。"))
        }
        if let tab, FinderWindow.tabs(of: window).selected != tab {
            guard AXUIElementPerformAction(tab, kAXPressAction as CFString) == .success else {
                throw Failure(localized("这个访达标签页已经不可用。"))
            }
        }
        let confirmed = try await wait {
            guard finder.isActive, let front = FinderWindow.focused(in: finder) else { return false }
            if let selectedIndex {
                let current = FinderWindow.tabs(of: front)
                return current.group == initial.group && current.all.indices.contains(selectedIndex)
                    && current.selected == current.all[selectedIndex]
            }
            return front == window
        }
        guard confirmed else { throw Failure(localized("未能切换到选定的访达位置。")) }
    }

    static func isDirectory(_ url: URL) -> Bool {
        var directory: ObjCBool = false
        return url.isFileURL && FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
    }

    static func newTab(at url: URL) async throws {
        guard let finder = FinderWindow.application else { throw Failure(localized("请在系统设置中允许右手使用辅助功能。")) }
        guard isDirectory(url) else {
            throw Failure(localized("文件夹不可用：\(url.path)"))
        }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        guard let windows = FinderWindow.value(app, kAXWindowsAttribute) as? [AXUIElement] else {
            throw Failure(localized("无法读取访达窗口。"))
        }
        guard let original = windows.first(where: FinderWindow.isBrowser) else {
            guard NSWorkspace.shared.open(url) else { throw Failure(localized("无法打开目标文件夹")) }
            return
        }
        try await focus(original, tab: nil)
        let before = FinderWindow.tabs(of: original)
        try pressMenu(in: app, key: "T", modifiers: 0)
        var created: (window: AXUIElement, tab: AXUIElement)?
        let newTabReady = try await wait {
            guard finder.isActive, let front = FinderWindow.focused(in: finder), FinderWindow.isBrowser(front) else { return false }
            let now = FinderWindow.tabs(of: front)
            guard front != original, before.group == nil || now.group == before.group,
                  now.all.count > before.all.count, let tab = now.selected, !before.all.contains(tab) else { return false }
            created = (front, tab)
            return true
        }
        guard newTabReady, let (window, tab) = created else {
            throw Failure(localized("访达没有打开新标签页。"))
        }
        if FinderWindow.folder(of: window)?.path == url.path { return }
        if FinderAutomation.check(ask: false) == .granted {
            try setFolder(url, of: window)
        } else {
            try await enterPath(url, in: window, tab: tab, finder: finder, app: app)
        }
        let arrived = try await wait {
            FinderWindow.isBrowser(window) && FinderWindow.folder(of: window)?.path == url.path
        }
        guard arrived else { throw Failure(localized("访达尚未确认目标文件夹。")) }
    }

    private static let changeFolder = NSAppleScript(source: """
        on navigate(folderPath, expectedTitle, expectedBounds)
            with timeout of 2 seconds
                tell application "Finder"
                    if not frontmost then return false
                    set w to front Finder window
                    if (name of w) is not expectedTitle or (bounds of w) is not expectedBounds then return false
                    set target of w to (POSIX file folderPath as alias)
                    return true
                end tell
            end timeout
        end navigate
        """)

    private static func setFolder(_ url: URL, of window: AXUIElement) throws {
        guard let changeFolder, let frame = FinderWindow.frame(of: window) else {
            throw Failure(localized("无法读取访达窗口。"))
        }
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kASAppleScriptSuite), eventID: AEEventID(kASSubroutineEvent),
                                           targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                           transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string: "navigate"), forKeyword: AEKeyword(keyASSubroutineName))
        let args = NSAppleEventDescriptor.list(), bounds = NSAppleEventDescriptor.list()
        args.insert(NSAppleEventDescriptor(string: url.path), at: 1)
        args.insert(NSAppleEventDescriptor(string: FinderWindow.title(window)), at: 2)
        for (index, value) in [frame.minX, frame.minY, frame.maxX, frame.maxY].enumerated() {
            bounds.insert(NSAppleEventDescriptor(int32: Int32(clamping: Int(value.rounded()))), at: index + 1)
        }
        args.insert(bounds, at: 3)
        event.setParam(args, forKeyword: AEKeyword(keyDirectObject))
        var error: NSDictionary?
        guard changeFolder.executeAppleEvent(event, error: &error).booleanValue, error == nil else {
            throw Failure(error?[NSAppleScript.errorMessage] as? String ?? localized("访达尚未确认目标文件夹。"))
        }
    }

    private static func enterPath(_ url: URL, in window: AXUIElement, tab created: AXUIElement,
                                  finder: NSRunningApplication, app: AXUIElement) async throws {
        try pressMenu(in: app, key: "G", modifiers: 1)
        var input: AXUIElement?
        let hasField = try await wait {
            guard finder.isActive, FinderWindow.tabs(of: window).selected == created,
                  let sheet = (FinderWindow.value(window, "AXSheets") as? [AXUIElement])?.first
                    ?? FinderWindow.children(window).first(where: { FinderWindow.value($0, kAXRoleAttribute) as? String == kAXSheetRole })
            else { return false }
            input = textField(in: sheet)
            return input != nil
        }
        guard hasField, let input,
              AXUIElementSetAttributeValue(input, kAXValueAttribute as CFString, url.path as CFString) == .success,
              FinderWindow.value(input, kAXValueAttribute) as? String == url.path,
              finder.isActive, FinderWindow.tabs(of: window).selected == created else {
            throw Failure(localized("无法在访达中输入目标路径。"))
        }
        let ready = try await wait {
            guard finder.isActive, FinderWindow.tabs(of: window).selected == created,
                  let sheet = FinderWindow.focused(in: finder),
                  FinderWindow.value(sheet, kAXIdentifierAttribute) as? String == "GoToWindow" else { return false }
            return containsResult(for: url, in: sheet)
        }
        guard ready, AXUIElementSetAttributeValue(input, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success,
              finder.isActive, FinderWindow.tabs(of: window).selected == created else {
            throw Failure(localized("无法在访达中输入目标路径。"))
        }
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 36, keyDown: down)
            event?.flags = []
            event?.postToPid(finder.processIdentifier)
        }
    }

    private static func containsResult(for url: URL, in item: AXUIElement) -> Bool {
        if FinderWindow.value(item, kAXRoleAttribute) as? String == kAXListRole {
            return FinderWindow.value(item, kAXIdentifierAttribute) as? String == url.path
        }
        if FinderWindow.value(item, kAXRoleAttribute) as? String == kAXRowRole,
           FinderWindow.value(item, kAXSelectedAttribute) as? Bool != true { return false }
        return FinderWindow.children(item).contains { containsResult(for: url, in: $0) }
    }

    private static func textField(in item: AXUIElement) -> AXUIElement? {
        let role = FinderWindow.value(item, kAXRoleAttribute) as? String
        if role == kAXTextFieldRole || role == kAXComboBoxRole { return item }
        for child in FinderWindow.children(item) {
            if let field = textField(in: child) { return field }
        }
        return nil
    }

    private static func pressMenu(in app: AXUIElement, key: String, modifiers: Int) throws {
        guard let bar = FinderWindow.element(app, kAXMenuBarAttribute) else { throw Failure(localized("无法使用访达的导航菜单。")) }
        for group in FinderWindow.children(bar) {
            for menu in FinderWindow.children(group) {
                for item in FinderWindow.children(menu) {
                    guard FinderWindow.value(item, kAXMenuItemCmdCharAttribute) as? String == key,
                          FinderWindow.value(item, kAXMenuItemCmdModifiersAttribute) as? Int == modifiers,
                          FinderWindow.value(item, kAXEnabledAttribute) as? Bool == true else { continue }
                    if AXUIElementPerformAction(item, kAXPressAction as CFString) == .success { return }
                }
            }
        }
        throw Failure(localized("无法使用访达的导航菜单。"))
    }

    private static func wait(until condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(2)
        repeat {
            try Task.checkCancellation()
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(50))
        } while ContinuousClock.now < deadline
        return false
    }
}
