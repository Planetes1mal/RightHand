import Foundation

/// 新建分组对话框中的动作及其原位置。
public struct MenuGroupCandidate: Sendable, Equatable {
    public let position: MenuPosition
    public let action: MenuAction
    public let title: String
    public let locationTitle: String
}

public extension MenuEditing {
    static func newGroupCandidates(in items: [MenuItemConfig], using config: RightHandConfig) -> [MenuGroupCandidate] {
        positions(in: items).compactMap { position in
            guard let item = item(at: position, in: items), case .action(let action) = item.kind else { return nil }
            let parentGroup: MenuGroup?
            if position.child != nil, case .group(let group) = items[position.topLevel].kind {
                parentGroup = group
            } else {
                parentGroup = nil
            }
            return MenuGroupCandidate(
                position: position,
                action: action,
                title: item.title(using: config, parentGroup: parentGroup),
                locationTitle: locationTitle(at: position, in: items, using: config)
            )
        }
    }

    /// 按菜单原顺序移动勾选的动作，保留原分组和分隔线。
    static func creatingGroup(
        in items: [MenuItemConfig],
        selected: [MenuPosition],
        title: String,
        symbol: String,
        id: String = UUID().uuidString
    ) -> MenuEditResult {
        // 原型的新建分组对话框去掉名称首尾空白后再检查和保存。
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let selected = Set(selected)
        let ordered = positions(in: items).filter { position in
            guard selected.contains(position), let item = item(at: position, in: items) else { return false }
            if case .action = item.kind { return true }
            return false
        }
        guard !title.isEmpty, let first = ordered.first else {
            return MenuEditResult(items: items, selection: nil)
        }

        let moved = ordered.compactMap { item(at: $0, in: items) }
        let group = MenuItemConfig(kind: .customGroup(id: id), title: title, symbol: symbol, children: moved)
        let originalInsertion = first.topLevel + (first.child == nil ? 0 : 1)
        let movingPositions = Set(ordered)
        var result: [MenuItemConfig] = []
        var insertion = 0
        for (index, original) in items.enumerated() {
            if index == originalInsertion {
                insertion = result.count
                result.append(group)
            }
            guard !movingPositions.contains(MenuPosition(topLevel: index)) else { continue }
            var item = original
            if item.isGroup {
                item.children = item.children.enumerated().compactMap { childIndex, child in
                    movingPositions.contains(MenuPosition(topLevel: index, child: childIndex)) ? nil : child
                }
            }
            result.append(item)
        }
        if originalInsertion == items.count {
            insertion = result.count
            result.append(group)
        }
        return MenuEditResult(items: result, selection: MenuPosition(topLevel: insertion), expandedGroupID: id)
    }
}
