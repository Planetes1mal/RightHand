import Foundation

/// 菜单只支持一级项和一层子项，位置随一次编辑的结果一起返回。
public struct MenuPosition: Hashable, Sendable {
    public var topLevel: Int
    public var child: Int?

    public init(topLevel: Int, child: Int? = nil) {
        self.topLevel = topLevel
        self.child = child
    }
}

public struct MenuEditResult: Sendable, Equatable {
    public var items: [MenuItemConfig]
    public var selection: MenuPosition?
    public var expandedGroupID: String?

    public init(items: [MenuItemConfig], selection: MenuPosition?, expandedGroupID: String? = nil) {
        self.items = items
        self.selection = selection
        self.expandedGroupID = expandedGroupID
    }
}

public enum MenuCheckState: Sendable, Equatable {
    case off, mixed, on
}

public enum MenuMoveDirection: Sendable, Equatable {
    case up, down
}

public enum MenuLocation: Hashable, Sendable {
    case topLevel
    case group(id: String)
}

public struct MenuLocationOption: Sendable, Equatable {
    public var location: MenuLocation
    public var title: String
}

public struct MenuAddCandidate: Sendable, Equatable {
    public var kind: MenuItemConfig.Kind
    public var title: String
    public var symbol: String
}

public struct MenuAddSection: Sendable, Equatable {
    public var title: String
    public var candidates: [MenuAddCandidate]
}

public struct MenuItemInfo: Sendable, Equatable {
    public var title: String
    public var defaultTitle: String
    public var symbol: String
    public var detail: String
    public var locationTitle: String
    public var location: MenuLocation
    public var isCopyFormat: Bool
    public var checkState: MenuCheckState?
    public var isEmptyGroup: Bool
    public var canMoveUp: Bool
    public var canMoveDown: Bool
    public var sceneWarning: String?
}

/// 设置界面只保存这些纯函数的结果，不另写菜单编辑规则。
public enum MenuEditing {
    public static func item(at position: MenuPosition, in items: [MenuItemConfig]) -> MenuItemConfig? {
        guard items.indices.contains(position.topLevel) else { return nil }
        let item = items[position.topLevel]
        guard let child = position.child else { return item }
        guard item.isGroup, item.children.indices.contains(child) else { return nil }
        return item.children[child]
    }

    public static func positions(in items: [MenuItemConfig]) -> [MenuPosition] {
        items.indices.flatMap { topLevel in
            [MenuPosition(topLevel: topLevel)] + items[topLevel].children.indices.map {
                MenuPosition(topLevel: topLevel, child: $0)
            }
        }
    }

    public static func checkState(of item: MenuItemConfig) -> MenuCheckState? {
        switch item.kind {
        case .separator: return nil
        case .action: return item.enabled ? .on : .off
        case .group, .customGroup:
            let actions = item.children.filter { if case .action = $0.kind { true } else { false } }
            guard !actions.isEmpty else { return .off }
            let enabledCount = actions.filter(\.enabled).count
            return enabledCount == 0 ? .off : enabledCount == actions.count ? .on : .mixed
        }
    }

    public static func toggling(at position: MenuPosition, in items: [MenuItemConfig]) -> MenuEditResult {
        guard var item = item(at: position, in: items) else { return unchanged(items, selection: nil) }
        switch item.kind {
        case .separator: break
        case .action: item.enabled.toggle()
        case .group, .customGroup:
            let enabled = checkState(of: item) != .on
            for index in item.children.indices {
                if case .action = item.children[index].kind { item.children[index].enabled = enabled }
            }
        }
        return MenuEditResult(items: replacing(item, at: position, in: items), selection: position)
    }

    public static func addCandidates(in items: [MenuItemConfig], using config: RightHandConfig) -> [MenuAddSection] {
        let existing = actions(in: items)
        let groups = items.compactMap { item -> MenuGroup? in
            if case .group(let group) = item.kind { group } else { nil }
        }
        let groupCandidates = MenuGroup.allCases.filter { !groups.contains($0) }.map {
            MenuAddCandidate(kind: .group($0), title: $0.title, symbol: $0.symbol)
        }
        let copyActions: [MenuAction] = [.copyPath] + PathFormat.allCases.map(MenuAction.copyPathAs)
            + config.copyPath.customFormats.map { MenuAction.copyCustom($0.id) }
        let sections: [(String, [MenuAction])] = [
            (localized("复制路径"), copyActions),
            (localized("打开"), [.openInTerminal, .openInEditor]),
            (localized("新建"), [.newFolder] + FileTemplate.allCases.map(MenuAction.newFile)),
            (localized("文件归档"), TransferOperation.allCases.map(MenuAction.transfer)),
            (localized("其他"), [.agentSelfTest]),
        ]
        var result: [MenuAddSection] = []
        if !groupCandidates.isEmpty { result.append(MenuAddSection(title: localized("分组"), candidates: groupCandidates)) }
        for (title, actions) in sections {
            let candidates = actions.filter { !existing.contains($0) }.map {
                MenuAddCandidate(kind: .action($0), title: $0.fullTitle(using: config), symbol: $0.symbol)
            }
            if !candidates.isEmpty { result.append(MenuAddSection(title: title, candidates: candidates)) }
        }
        return result
    }

    public static func adding(
        _ kind: MenuItemConfig.Kind,
        after selection: MenuPosition?,
        to items: [MenuItemConfig],
        using config: RightHandConfig
    ) -> MenuEditResult {
        let selected = selection.flatMap { item(at: $0, in: items) }
        let selection = selected == nil ? nil : selection
        var added: MenuItemConfig
        switch kind {
        case .action, .group:
            guard addCandidates(in: items, using: config).flatMap(\.candidates).contains(where: { $0.kind == kind }) else {
                return unchanged(items, selection: selection)
            }
            added = MenuItemConfig(kind: kind)
            if case .group = kind {
                let existing = actions(in: items)
                added.children.removeAll { if case .action(let action) = $0.kind { existing.contains(action) } else { false } }
            }
        case .separator:
            added = MenuItemConfig(kind: .separator)
        case .customGroup:
            // 新建分组需要名称及要移入的动作，由专门的操作处理。
            return unchanged(items, selection: selection)
        }

        var result = items
        if case .action = kind, let selection, let selected, selected.isGroup {
            let child = result[selection.topLevel].children.count
            result[selection.topLevel].children.append(added)
            return MenuEditResult(items: result, selection: MenuPosition(topLevel: selection.topLevel, child: child), expandedGroupID: selected.groupID)
        }
        if !added.isGroup, let selection, let child = selection.child {
            result[selection.topLevel].children.insert(added, at: child + 1)
            return MenuEditResult(items: result, selection: MenuPosition(topLevel: selection.topLevel, child: child + 1))
        }
        let insertion = selection.map { $0.topLevel + 1 } ?? result.count
        result.insert(added, at: insertion)
        return MenuEditResult(items: result, selection: MenuPosition(topLevel: insertion))
    }

    public static func removing(at position: MenuPosition?, from items: [MenuItemConfig]) -> MenuEditResult {
        guard let position, item(at: position, in: items) != nil else { return unchanged(items, selection: nil) }
        var result = items
        if let child = position.child { result[position.topLevel].children.remove(at: child) }
        else { result.remove(at: position.topLevel) }
        return MenuEditResult(items: result, selection: nil)
    }

    public static func moving(_ position: MenuPosition, direction: MenuMoveDirection, in items: [MenuItemConfig]) -> MenuEditResult {
        guard item(at: position, in: items) != nil else { return unchanged(items, selection: nil) }
        let offset = direction == .up ? -1 : 1
        var result = items
        if let child = position.child {
            let target = child + offset
            guard result[position.topLevel].children.indices.contains(target) else { return unchanged(items, selection: position) }
            result[position.topLevel].children.swapAt(child, target)
            return MenuEditResult(items: result, selection: MenuPosition(topLevel: position.topLevel, child: target))
        }
        let target = position.topLevel + offset
        guard result.indices.contains(target) else { return unchanged(items, selection: position) }
        result.swapAt(position.topLevel, target)
        return MenuEditResult(items: result, selection: MenuPosition(topLevel: target))
    }

    public static func relocating(_ position: MenuPosition, to location: MenuLocation, in items: [MenuItemConfig]) -> MenuEditResult {
        guard let item = item(at: position, in: items), !item.isGroup else { return unchanged(items, selection: position) }
        switch location {
        case .topLevel:
            guard let child = position.child else { return unchanged(items, selection: position) }
            var result = items
            result[position.topLevel].children.remove(at: child)
            result.insert(item, at: position.topLevel + 1)
            return MenuEditResult(items: result, selection: MenuPosition(topLevel: position.topLevel + 1))
        case .group(let id):
            guard let originalTarget = items.firstIndex(where: { $0.groupID == id }) else { return unchanged(items, selection: position) }
            if position.child != nil, originalTarget == position.topLevel { return unchanged(items, selection: position) }
            var result = items
            let target: Int
            if let child = position.child {
                result[position.topLevel].children.remove(at: child)
                target = originalTarget
            } else {
                result.remove(at: position.topLevel)
                target = originalTarget > position.topLevel ? originalTarget - 1 : originalTarget
            }
            let child = result[target].children.count
            result[target].children.append(item)
            return MenuEditResult(items: result, selection: MenuPosition(topLevel: target, child: child), expandedGroupID: id)
        }
    }

    public static func changingTitle(_ title: String, at position: MenuPosition, in items: [MenuItemConfig], using config: RightHandConfig) -> MenuEditResult {
        guard var item = item(at: position, in: items), item.kind != .separator else { return unchanged(items, selection: position) }
        if case .customGroup = item.kind {
            item.title = title.isEmpty ? nil : title
        } else {
            let defaultTitle = item.defaultTitle(using: config, parentGroup: parentGroup(at: position, in: items))
            item.title = title.isEmpty || title == defaultTitle ? nil : title
        }
        return MenuEditResult(items: replacing(item, at: position, in: items), selection: position)
    }

    public static func changingSymbol(_ symbol: String, at position: MenuPosition, in items: [MenuItemConfig]) -> MenuEditResult {
        guard var item = item(at: position, in: items), item.kind != .separator else { return unchanged(items, selection: position) }
        if case .customGroup = item.kind {
            item.symbol = symbol
        } else {
            item.symbol = nil
            item.symbol = symbol == item.resolvedSymbol ? nil : symbol
        }
        return MenuEditResult(items: replacing(item, at: position, in: items), selection: position)
    }

    public static func locationTitle(at position: MenuPosition, in items: [MenuItemConfig], using config: RightHandConfig) -> String {
        guard position.child != nil, items.indices.contains(position.topLevel) else { return localized("一级菜单") }
        return items[position.topLevel].title(using: config)
    }

    public static func locationOptions(in items: [MenuItemConfig], using config: RightHandConfig) -> [MenuLocationOption] {
        [MenuLocationOption(location: .topLevel, title: localized("一级菜单"))] + items.compactMap { item in
            item.groupID.map { MenuLocationOption(location: .group(id: $0), title: item.title(using: config)) }
        }
    }

    public static func addDestinationDescription(selection: MenuPosition?, in items: [MenuItemConfig], using config: RightHandConfig) -> String {
        guard let selection, let selected = item(at: selection, in: items) else { return localized("会加到一级菜单。") }
        if selected.isGroup { return localized("会加到「\(selected.title(using: config))」里。") }
        if selection.child != nil { return localized("会加到「\(locationTitle(at: selection, in: items, using: config))」里。") }
        return localized("会加到一级菜单。")
    }

    public static func topLevelCount(in items: [MenuItemConfig]) -> Int {
        items.filter { $0.kind != .separator }.count
    }

    public static func selectionAfterCollapsing(_ selection: MenuPosition?, groupIDs: Set<String>, in items: [MenuItemConfig]) -> MenuPosition? {
        guard let selection, item(at: selection, in: items) != nil else { return nil }
        if selection.child != nil, let id = items[selection.topLevel].groupID, groupIDs.contains(id) {
            return MenuPosition(topLevel: selection.topLevel)
        }
        return selection
    }

    public static func itemInfo(at position: MenuPosition, in items: [MenuItemConfig], using config: RightHandConfig, scene: MenuScene? = nil) -> MenuItemInfo? {
        guard let item = item(at: position, in: items) else { return nil }
        let parent = parentGroup(at: position, in: items)
        let locationTitle = locationTitle(at: position, in: items, using: config)
        let location: MenuLocation = position.child.flatMap { _ in items[position.topLevel].groupID }.map { .group(id: $0) } ?? .topLevel
        let place = position.child == nil ? localized("在一级菜单里") : localized("在「\(locationTitle)」里")
        // 说明由几段并列的短语组成，段与段之间的标点也跟着语言走。
        let comma = localized("，")
        let copyFormat: Bool
        let detail: String
        let actions: [MenuAction]
        switch item.kind {
        case .action(let action):
            copyFormat = action.defaultGroup == .copyPathAs
            detail = (copyFormat ? localized("复制格式") : localized("菜单项")) + comma + place
            actions = [action]
        case .separator:
            copyFormat = false
            detail = localized("分隔线") + comma + place
            actions = []
        case .group, .customGroup:
            copyFormat = false
            let children = item.children.filter { if case .action = $0.kind { true } else { false } }
            let disabled = children.filter { !$0.enabled }.count
            let kind = if case .group = item.kind { localized("内置分组") } else { localized("自建分组") }
            detail = kind + comma + localized("\(children.count) 项") + (disabled > 0 ? comma + localized("关掉了 \(disabled) 项") : "")
            actions = children.compactMap { if case .action(let action) = $0.kind { action } else { nil } }
        }
        let sceneWarning = scene.flatMap { scene -> String? in
            guard !actions.isEmpty, actions.allSatisfy({ !$0.isVisible(for: scene.selection) }) else { return nil }
            if actions.allSatisfy({ if case .transfer = $0 { true } else { false } }) {
                return localized("「\(scene.title)」场景下不会显示：移动和复制需要先选中文件或文件夹。")
            }
            return localized("「\(scene.title)」场景下不会显示：新建只在文件夹和空白处出现。")
        }
        let index = position.child ?? position.topLevel
        let count = position.child == nil ? items.count : items[position.topLevel].children.count
        return MenuItemInfo(
            title: item.title(using: config, parentGroup: parent),
            defaultTitle: item.defaultTitle(using: config, parentGroup: parent),
            symbol: item.resolvedSymbol, detail: detail, locationTitle: locationTitle, location: location,
            isCopyFormat: copyFormat, checkState: checkState(of: item), isEmptyGroup: item.isGroup && actions.isEmpty,
            canMoveUp: index > 0, canMoveDown: index + 1 < count, sceneWarning: sceneWarning
        )
    }

    static func replacing(_ item: MenuItemConfig, at position: MenuPosition, in items: [MenuItemConfig]) -> [MenuItemConfig] {
        var result = items
        if let child = position.child { result[position.topLevel].children[child] = item }
        else { result[position.topLevel] = item }
        return result
    }

    private static func actions(in items: [MenuItemConfig]) -> Set<MenuAction> {
        Set(positions(in: items).compactMap { position in
            guard let item = item(at: position, in: items), case .action(let action) = item.kind else { return nil }
            return action
        })
    }

    private static func parentGroup(at position: MenuPosition, in items: [MenuItemConfig]) -> MenuGroup? {
        guard position.child != nil, items.indices.contains(position.topLevel), case .group(let group) = items[position.topLevel].kind else { return nil }
        return group
    }

    private static func unchanged(_ items: [MenuItemConfig], selection: MenuPosition?) -> MenuEditResult {
        MenuEditResult(items: items, selection: selection)
    }
}
