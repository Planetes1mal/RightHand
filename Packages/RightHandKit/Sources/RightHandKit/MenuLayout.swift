import Foundation

/// 右键、工具栏和快捷键菜单共用的内容。
public indirect enum MenuEntry: Sendable, Equatable {
    /// symbol 为空字符串表示没有图标。
    case action(MenuAction, title: String, symbol: String)
    /// nil 路径表示选择新的目标文件夹，选中对象仍来自菜单打开时的快照。
    case destination(TransferOperation, path: String?, title: String, symbol: String)
    /// 内置分组的 id 为 rawValue，自建分组的 id 为配置里的标识。
    case submenu(id: String, title: String, symbol: String, entries: [MenuEntry])
    case separator
}

public enum MenuLayout {
    public static func entries(for selection: MenuSelection, config: RightHandConfig, history: TransferHistory = TransferHistory()) -> [MenuEntry] {
        entries(from: config.menu.items(for: MenuScene(selection: selection)), selection: selection, config: config, history: history)
    }

    private static func entries(
        from items: [MenuItemConfig],
        selection: MenuSelection,
        config: RightHandConfig,
        history: TransferHistory,
        parentGroup: MenuGroup? = nil,
        allowsGroups: Bool = true
    ) -> [MenuEntry] {
        var entries: [MenuEntry] = []
        for item in items {
            switch item.kind {
            case .action(let action):
                if case .copyCustom(let id) = action {
                    guard let format = config.copyPath.customFormat(id: id), !format.template.isEmpty else { continue }
                }
                if item.enabled, action.isVisible(for: selection) {
                    let title = item.title(using: config, parentGroup: parentGroup)
                    if case .transfer(let operation) = action {
                        entries.append(.submenu(id: action.id, title: title, symbol: item.resolvedSymbol,
                                                entries: destinations(for: operation, settings: config.transfer, history: history)))
                    } else {
                        entries.append(.action(action, title: title, symbol: item.resolvedSymbol))
                    }
                }
            case .group, .customGroup:
                guard allowsGroups, let id = item.groupID else { continue }
                let group: MenuGroup?
                if case .group(let builtIn) = item.kind { group = builtIn } else { group = nil }
                let children = Self.entries(from: item.children, selection: selection, config: config, history: history, parentGroup: group, allowsGroups: false)
                if !children.isEmpty {
                    entries.append(.submenu(id: id, title: item.title(using: config), symbol: item.resolvedSymbol, entries: children))
                }
            case .separator:
                // 同时清掉开头和连续的分隔线。
                if let last = entries.last, last != .separator { entries.append(.separator) }
            }
        }
        if entries.last == .separator { entries.removeLast() }
        return entries
    }

    private static func destinations(for operation: TransferOperation, settings: TransferSettings, history: TransferHistory) -> [MenuEntry] {
        let favorites = settings.favorites
        let recent = history.destinations.filter { !favorites.contains($0) }
        let paths = favorites + recent
        let names = paths.map { URL(filePath: $0).lastPathComponent }
        func entry(_ path: String, symbol: String) -> MenuEntry {
            let name = URL(filePath: path).lastPathComponent
            // 同名目标必须在点击前能区分，不仅依靠悬停提示。
            let title = names.filter { $0 == name }.count > 1 || name.isEmpty
                ? (path as NSString).abbreviatingWithTildeInPath : name
            return .destination(operation, path: path, title: title, symbol: symbol)
        }
        var entries = favorites.map { entry($0, symbol: "pin.fill") }
        if !favorites.isEmpty && !recent.isEmpty { entries.append(.separator) }
        entries += recent.map { entry($0, symbol: "clock") }
        if !entries.isEmpty { entries.append(.separator) }
        entries.append(.destination(operation, path: nil, title: localized("选择文件夹…"), symbol: "folder"))
        return entries
    }
}

public extension MenuGroup {
    var title: String {
        switch self {
        case .copyPathAs: localized("复制路径为")
        case .new: localized("新建")
        case .more: localized("右手")
        }
    }

    var symbol: String {
        switch self {
        case .copyPathAs: "doc.on.doc"
        case .new: "plus.square.on.square"
        case .more: "hand.point.up.left"
        }
    }

    var actions: [MenuAction] {
        switch self {
        case .copyPathAs: PathFormat.allCases.map(MenuAction.copyPathAs)
        case .new: [.newFolder] + FileTemplate.allCases.map(MenuAction.newFile)
        case .more: [.agentSelfTest]
        }
    }
}
