import AppKit
import ApplicationServices
import RightHandKit

struct FinderFolderTarget: Equatable {
    let window: AXUIElement
    let url: URL
    let tab: AXUIElement?

    static func current() -> Self? {
        guard let finder = FinderWindow.application, finder.isActive,
              let window = FinderWindow.focused(in: finder), FinderWindow.isBrowser(window),
              let url = FinderWindow.folder(of: window) else { return nil }
        return Self(window: window, url: url, tab: FinderWindow.tabs(of: window).selected)
    }
}

enum FinderWindow {
    static var application: NSRunningApplication? {
        guard AXIsProcessTrusted() else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    }

    static func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    static func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        guard let object = value(parent, name), CFGetTypeID(object) == AXUIElementGetTypeID() else { return nil }
        return (object as! AXUIElement)
    }

    static func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    static func focused(in finder: NSRunningApplication) -> AXUIElement? {
        element(AXUIElementCreateApplication(finder.processIdentifier), kAXFocusedWindowAttribute)
    }

    static func isBrowser(_ element: AXUIElement) -> Bool {
        value(element, kAXIdentifierAttribute) as? String == "FinderWindow"
            && value(element, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole
    }

    static func tabs(of window: AXUIElement) -> (all: [AXUIElement], selected: AXUIElement?, group: AXUIElement?) {
        guard let group = children(window).first(where: { value($0, kAXRoleAttribute) as? String == kAXTabGroupRole })
        else { return ([], nil, nil) }
        let items = value(group, kAXTabsAttribute) as? [AXUIElement]
            ?? children(group).filter { value($0, kAXRoleAttribute) as? String == kAXRadioButtonRole }
        return (items, items.first { (value($0, kAXValueAttribute) as? NSNumber)?.boolValue == true }, group)
    }

    static func title(_ element: AXUIElement) -> String {
        value(element, kAXTitleAttribute) as? String ?? ""
    }

    static func url(_ object: AnyObject?) -> URL? {
        let url = (object as? URL) ?? (object as? String).flatMap(URL.init(string:))
        guard let url, url.isFileURL, let path = (url as NSURL).filePathURL?.standardizedFileURL,
              !["cannedsearch", "savedsearch"].contains(path.pathExtension.lowercased()) else { return nil }
        return path
    }

    static func folder(of window: AXUIElement, fallback: (AXUIElement, String) -> URL? = {
        scriptedFolder(of: $0, title: $1, in: scriptedTargets())
    }) -> URL? {
        guard !containsSearch(in: window) else { return nil }
        if let url = url(value(window, kAXDocumentAttribute)), url.hasDirectoryPath { return url }
        let name = title(window)
        guard !name.isEmpty else { return nil }

        if let bar = pathBar(in: window) {
            let matches = children(bar).suffix(2).filter { value($0, kAXValueAttribute) as? String == name }
            if matches.count == 1, let result = url(value(matches[0], kAXURLAttribute)), result.hasDirectoryPath {
                return result
            }
        }
        return fallback(window, name)
    }

    private static func containsSearch(in window: AXUIElement) -> Bool {
        func searching(_ item: AXUIElement) -> Bool {
            switch value(item, kAXRoleAttribute) as? String {
            case kAXTextFieldRole:
                return value(item, kAXSubroleAttribute) as? String == kAXSearchFieldSubrole
                    && (value(item, kAXValueAttribute) as? String)?.isEmpty == false
            case kAXToolbarRole, kAXGroupRole:
                return children(item).contains(where: searching)
            default: return false
            }
        }
        return children(window).first { value($0, kAXRoleAttribute) as? String == kAXToolbarRole }.map(searching) ?? false
    }

    private static func pathBar(in element: AXUIElement) -> AXUIElement? {
        for child in children(element) {
            switch value(child, kAXRoleAttribute) as? String {
            case kAXListRole: return child
            case kAXSplitGroupRole:
                if let bar = pathBar(in: child) { return bar }
            default: continue
            }
        }
        return nil
    }

    private static let targetsScript = NSAppleScript(source: """
        with timeout of 1 second
            tell application "Finder"
                set targets to {}
                repeat with w in (get Finder windows)
                    try
                        set folderTarget to target of w
                        if class of folderTarget is folder or class of folderTarget is disk then
                            if name of w is displayed name of folderTarget then
                                set end of targets to {name of w, bounds of w, URL of folderTarget}
                            end if
                        end if
                    end try
                end repeat
                return targets
            end tell
        end timeout
        """)

    static func scriptedTargets() -> NSAppleEventDescriptor? {
        guard FinderAutomation.check(ask: false) == .granted, let targetsScript else { return nil }
        var error: NSDictionary?
        let rows = targetsScript.executeAndReturnError(&error)
        return error == nil ? rows : nil
    }

    static func scriptedFolder(of window: AXUIElement, title: String, in rows: NSAppleEventDescriptor?) -> URL? {
        guard let rows, rows.numberOfItems > 0, let frame = frame(of: window) else { return nil }
        var matches = Set<URL>()
        for index in 1...rows.numberOfItems {
            guard let row = rows.atIndex(index), row.atIndex(1)?.stringValue == title,
                  let bounds = row.atIndex(2), bounds.numberOfItems == 4,
                  let string = row.atIndex(3)?.stringValue, let result = url(string as NSString) else { continue }
            let edges = [frame.minX, frame.minY, frame.maxX, frame.maxY]
            if edges.enumerated().allSatisfy({ index, edge in
                guard let number = bounds.atIndex(index + 1)?.int32Value else { return false }
                return abs(CGFloat(number) - edge) <= 2
            }) { matches.insert(result) }
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = value(window, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = value(window, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        return CGRect(origin: origin, size: dimensions)
    }

    static func canArrange(_ window: AXUIElement) -> Bool {
        value(window, "AXFullScreen") as? Bool == false
            && value(window, kAXMinimizedAttribute) as? Bool == false
    }

    static func fittedFrame(_ saved: CGRect, current: CGRect, screens: [CGRect]) -> CGRect? {
        guard saved.minX.isFinite, saved.minY.isFinite, saved.width.isFinite, saved.height.isFinite,
              saved.size.width > 0, saved.size.height > 0 else { return nil }
        func screen(for rect: CGRect) -> CGRect? {
            screens.compactMap { screen -> (CGRect, CGFloat)? in
                let overlap = screen.intersection(rect)
                return overlap.isEmpty ? nil : (screen, overlap.width * overlap.height)
            }.max { $0.1 < $1.1 }?.0
        }
        guard let visible = screen(for: saved) ?? screen(for: current) ?? screens.first else { return nil }
        let width = min(saved.width, visible.width), height = min(saved.height, visible.height)
        return CGRect(x: min(max(saved.minX, visible.minX), visible.maxX - width),
                      y: min(max(saved.minY, visible.minY), visible.maxY - height), width: width, height: height)
    }

    static func arrange(_ window: AXUIElement, using saved: FinderWindowFrame) {
        guard canArrange(window), let current = frame(of: window),
              let primary = NSScreen.screens.first else { return }
        let screens = NSScreen.screens.map { screen in
            let visible = screen.visibleFrame
            return CGRect(x: visible.minX, y: primary.frame.maxY - visible.maxY, width: visible.width, height: visible.height)
        }
        let requested = CGRect(x: saved.x, y: saved.y, width: saved.width, height: saved.height)
        guard let fitted = fittedFrame(requested, current: current, screens: screens) else { return }
        var size = fitted.size, origin = fitted.origin
        if let position = AXValueCreate(.cgPoint, &origin), let dimensions = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        }
    }
}
