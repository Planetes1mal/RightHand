/// 菜单里的一项。访达右键菜单和快捷键菜单都从这里生成，保证两边一致。
public indirect enum MenuEntry: Sendable, Equatable {
    /// symbol 为空字符串表示没有图标。
    case action(MenuAction, title: String, symbol: String)
    /// 内置分组的 id 为 rawValue，自建分组的 id 为配置里的标识。
    case submenu(id: String, title: String, symbol: String, entries: [MenuEntry])
    case separator
}

public enum MenuLayout {
    public static func entries(for selection: MenuSelection, config: RightHandConfig) -> [MenuEntry] {
        entries(from: config.menu.items(for: MenuScene(selection: selection)), selection: selection, config: config)
    }

    private static func entries(
        from items: [MenuItemConfig],
        selection: MenuSelection,
        config: RightHandConfig,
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
                    entries.append(.action(action, title: item.title(using: config, parentGroup: parentGroup), symbol: item.resolvedSymbol))
                }
            case .group, .customGroup:
                guard allowsGroups, let id = item.groupID else { continue }
                let group: MenuGroup?
                if case .group(let builtIn) = item.kind { group = builtIn } else { group = nil }
                let children = Self.entries(from: item.children, selection: selection, config: config, parentGroup: group, allowsGroups: false)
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
}

public extension MenuGroup {
    var title: String {
        switch self {
        case .copyPathAs: "复制路径为"
        case .new: "新建"
        case .more: "右手"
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
