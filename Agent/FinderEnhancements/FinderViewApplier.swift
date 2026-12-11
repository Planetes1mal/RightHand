import AppKit
import ApplicationServices
import Carbon.HIToolbox
import RightHandKit

enum FinderViewApplier {
    static func apply(_ rule: FinderViewRule, to target: FinderFolderTarget) async {
        func stillCurrent() -> Bool { !Task.isCancelled && FinderFolderTarget.current() == target }

        guard rule != FinderViewRule(), stillCurrent(),
              let originalView = FinderViewMenu.currentView(in: target.window) else { return }

        func readMenu(for view: FinderViewMode, when ready: (FinderViewMenu) -> Bool = { _ in true }) async -> FinderViewMenu? {
            for attempt in 0..<16 {
                guard stillCurrent() else { return nil }
                if FinderViewMenu.currentView(in: target.window) == view,
                   let menu = FinderViewMenu(window: target.window), menu.checkedView == view,
                   menu.sortIsReady, view == .gallery || menu.usesGroups == menu.hasGroupMenu,
                   ready(menu) { return menu }
                if attempt < 15 { try? await Task.sleep(for: .milliseconds(100)) }
            }
            return nil
        }
        func press(_ item: AXUIElement?, in view: FinderViewMode) -> Bool {
            guard let item, FinderViewMenu.enabled(item), stillCurrent(),
                  FinderViewMenu.currentView(in: target.window) == view else { return false }
            return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
        }

        var view = originalView
        if view != .gallery && rule.view != .keep && rule.view != view {
            guard let controls = FinderViewMenu(window: target.window),
                  press(controls.item(titled: rule.view.finderTitles), in: view) else { return }
            view = rule.view
        }
        if rule.sort == .keep && (rule.group == .keep || view == .gallery) { return }

        guard var menu = await readMenu(for: view) else { return }
        var sortTitles = rule.sort.finderTitles
        if view != .gallery && rule.group != .keep {
            if rule.sort == .keep, let previous = menu.selectedSort { sortTitles = [previous] }
            if rule.group != .none, !menu.groups(by: rule.group),
               let keys = menu.shortcuts(group: rule.group, sortTitles: sortTitles),
               let source = CGEventSource(stateID: .privateState) {
                func canSend() -> Bool { stillCurrent() && FinderViewMenu.currentView(in: target.window) == view }
                guard canSend(), menu.send(keys.group, flags: [.maskControl, .maskCommand], source: source),
                      canSend(), menu.send(keys.sort, flags: [.maskControl, .maskAlternate, .maskCommand], source: source)
                else { return }
                if await readMenu(for: view, when: {
                    $0.groups(by: rule.group) && $0.sortItem(titled: sortTitles).map(FinderViewMenu.marked) == true
                }) != nil { return }
                guard let refreshed = await readMenu(for: view) else { return }
                menu = refreshed
            }
            if rule.group == .none, menu.usesGroups {
                let sort = menu.sortItem(titled: sortTitles)
                let clear = menu.groupItem(titled: rule.group.finderTitles) ?? menu.groupToggle
                guard press(clear, in: view) else { return }
                if sortTitles.isEmpty || press(sort, in: view) { return }
                guard let updated = await readMenu(for: view, when: { !$0.usesGroups }) else { return }
                menu = updated
            } else if rule.group != .none, !menu.usesGroups {
                guard press(menu.groupToggle, in: view),
                      let updated = await readMenu(for: view, when: { $0.usesGroups })
                else { return }
                menu = updated
            }
            if rule.group != .none, let choice = menu.groupItem(titled: rule.group.finderTitles),
               !FinderViewMenu.marked(choice) {
                guard press(choice, in: view) else { return }
                if sortTitles.isEmpty { return }
                guard let updated = await readMenu(for: view, when: {
                    $0.groups(by: rule.group)
                }) else { return }
                menu = updated
            }
        }
        if !sortTitles.isEmpty, let choice = menu.sortItem(titled: sortTitles), !FinderViewMenu.marked(choice) {
            _ = press(choice, in: view)
        }
    }
}

private struct FinderViewMenu {
    let pid: pid_t
    private let items: [AXUIElement]

    init?(window: AXUIElement) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success,
              let bar = FinderWindow.element(AXUIElementCreateApplication(pid), kAXMenuBarAttribute) else { return nil }
        let menus = FinderWindow.children(bar)
        guard let view = Self.item(in: menus, titled: ["View", "显示", "顯示方式"]),
              let contents = FinderWindow.children(view).first else { return nil }
        self.pid = pid
        items = FinderWindow.children(contents)
    }

    var checkedView: FinderViewMode? {
        [.icon, .list, .column, .gallery].first { mode in
            item(titled: mode.finderTitles).map(Self.marked) == true
        }
    }

    var groupToggle: AXUIElement? { item(titled: ["Use Groups", "使用群组", "使用群組"]) }
    var usesGroups: Bool { groupToggle.map(Self.marked) == true }

    private var sortItems: [AXUIElement] {
        submenu(titled: ["Sort By", "Sort Groups By", "排序方式", "群组排序方式", "群組排序方式", "排列方式", "群組排列方式"])
    }

    var selectedSort: String? {
        sortItems.first(where: Self.marked).flatMap { FinderWindow.value($0, kAXTitleAttribute) as? String }
    }

    var sortIsReady: Bool { sortItems.contains { Self.enabled($0) && Self.marked($0) } }

    func item(titled titles: [String]) -> AXUIElement? { Self.item(in: items, titled: titles) }

    private var groupItems: [AXUIElement] {
        submenu(titled: ["Group By", "分组方式", "群組分類", "分類方式"])
    }

    var hasGroupMenu: Bool { !groupItems.isEmpty }
    func groupItem(titled titles: [String]) -> AXUIElement? { Self.item(in: groupItems, titled: titles) }

    func groups(by order: FinderGroupOrder) -> Bool {
        usesGroups && groupItem(titled: order.finderTitles).map(Self.marked) == true
    }

    func sortItem(titled titles: [String]) -> AXUIElement? { Self.item(in: sortItems, titled: titles) }

    func send(_ key: CGKeyCode, flags: CGEventFlags, source: CGEventSource) -> Bool {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = flags
            event.postToPid(pid)
        }
        return true
    }

    func shortcuts(group order: FinderGroupOrder, sortTitles: [String]) -> (group: CGKeyCode, sort: CGKeyCode)? {
        func key(_ item: AXUIElement?, modifiers: AXMenuItemModifiers) -> CGKeyCode? {
            guard let item, Self.enabled(item),
                  FinderWindow.value(item, kAXMenuItemCmdModifiersAttribute) as? UInt32 == modifiers.rawValue,
                  let digit = FinderWindow.value(item, kAXMenuItemCmdCharAttribute) as? String else { return nil }
            switch digit {
            case "1": return CGKeyCode(kVK_ANSI_1)
            case "2": return CGKeyCode(kVK_ANSI_2)
            case "3": return CGKeyCode(kVK_ANSI_3)
            case "4": return CGKeyCode(kVK_ANSI_4)
            case "5": return CGKeyCode(kVK_ANSI_5)
            case "6": return CGKeyCode(kVK_ANSI_6)
            case "7": return CGKeyCode(kVK_ANSI_7)
            default: return nil
            }
        }
        let group = usesGroups ? groupItem(titled: order.finderTitles) : sortItem(titled: order.finderTitles)
        guard let toggle = groupToggle, Self.enabled(toggle),
              let groupKey = key(group, modifiers: usesGroups ? .control : [.control, .option]),
              let sortKey = key(sortItem(titled: sortTitles), modifiers: [.control, .option]) else { return nil }
        return (groupKey, sortKey)
    }

    private func submenu(titled titles: [String]) -> [AXUIElement] {
        guard let owner = item(titled: titles), let menu = FinderWindow.children(owner).first else { return [] }
        return FinderWindow.children(menu)
    }

    static func currentView(in element: AXUIElement) -> FinderViewMode? {
        switch FinderWindow.value(element, kAXIdentifierAttribute) as? String {
        case "IconView": return .icon
        case "ListView": return .list
        case "ColumnView": return .column
        case "GalleryView": return .gallery
        default: break
        }
        switch FinderWindow.value(element, kAXRoleAttribute) as? String {
        case kAXBrowserRole: return .column
        case kAXPopUpButtonRole:
            let value = FinderWindow.value(element, kAXValueAttribute) as? String
            return [.icon, .list, .column, .gallery].first { $0.finderTitles.contains(value ?? "") }
        case kAXWindowRole, kAXSplitGroupRole, kAXScrollAreaRole, kAXToolbarRole, kAXGroupRole:
            for child in FinderWindow.children(element) {
                if let mode = currentView(in: child) { return mode }
            }
            return nil
        default: return nil
        }
    }

    static func enabled(_ item: AXUIElement) -> Bool { FinderWindow.value(item, kAXEnabledAttribute) as? Bool == true }
    static func marked(_ item: AXUIElement) -> Bool {
        !(FinderWindow.value(item, kAXMenuItemMarkCharAttribute) as? String ?? "").isEmpty
    }

    private static func item(in items: [AXUIElement], titled titles: [String]) -> AXUIElement? {
        items.first { item in
            guard let title = FinderWindow.value(item, kAXTitleAttribute) as? String else { return false }
            return titles.contains(title)
        }
    }
}

private extension FinderViewMode {
    var finderTitles: [String] {
        switch self {
        case .keep: []
        case .icon: ["as Icons", "图标视图", "圖像"]
        case .list: ["as List", "列表视图", "列表"]
        case .column: ["as Columns", "分栏视图", "直欄"]
        case .gallery: ["as Gallery", "画廊视图", "圖庫"]
        }
    }
}

private extension FinderGroupOrder {
    var finderTitles: [String] {
        switch self {
        case .keep: []
        case .none: ["None", "无", "無"]
        case .name: ["Name", "名称", "名稱"]
        case .kind: ["Kind", "种类", "種類"]
        case .application: ["Application", "应用程序", "應用程式"]
        case .lastOpened: ["Date Last Opened", "上次打开日期", "上次打開日期", "上次開啟日期"]
        case .dateAdded: ["Date Added", "添加日期", "加入日期"]
        case .dateModified: ["Date Modified", "修改日期"]
        case .dateCreated: ["Date Created", "创建日期", "製作日期"]
        case .size: ["Size", "大小"]
        case .tags: ["Tags", "标签", "標籤"]
        }
    }
}

private extension FinderSortOrder {
    var finderTitles: [String] {
        if self == .snapToGrid { return ["Snap to Grid", "吸附到网格", "依格線排列"] }
        return FinderGroupOrder(rawValue: rawValue)?.finderTitles ?? []
    }
}
