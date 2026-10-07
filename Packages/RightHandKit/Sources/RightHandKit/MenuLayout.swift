/// 菜单里的一项。访达右键菜单和快捷键菜单都从这里生成，保证两边一致。
public indirect enum MenuEntry: Sendable, Equatable {
    case action(MenuAction)
    case submenu(title: String, symbol: String, entries: [MenuEntry])
    case separator
}

public enum MenuLayout {
    public static func entries(for selection: MenuSelection, config: RightHandConfig) -> [MenuEntry] {
        var entries: [MenuEntry] = []
        for item in config.menu.items where item.enabled {
            switch item.kind {
            case .action(let action):
                if action.isVisible(for: selection) { entries.append(.action(action)) }
            case .group(let group):
                let children = group.actions.filter { $0.isVisible(for: selection) }.map(MenuEntry.action)
                if !children.isEmpty {
                    entries.append(.submenu(title: group.title, symbol: group.symbol, entries: children))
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
