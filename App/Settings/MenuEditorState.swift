import Foundation
import Observation
import RightHandKit

struct MenuEditorNode: Identifiable {
    let id: UUID
    let emptyRowID: UUID
    var value: MenuItemConfig
    var children: [MenuEditorNode]

    init(item: MenuItemConfig) {
        id = UUID()
        emptyRowID = UUID()
        value = item
        children = item.children.map { MenuEditorNode(item: $0) }
    }

    var item: MenuItemConfig {
        var item = value
        item.children = children.map(\.item)
        return item
    }
}

struct MenuEditorRow: Identifiable {
    let id: UUID
    let nodeID: UUID
    let position: MenuPosition?
    let item: MenuItemConfig

    var isEmptyHint: Bool { position == nil }
}

@Observable
final class MenuEditorState {
    private(set) var scene: MenuScene?
    var selectedID: UUID?
    private(set) var nodes: [MenuEditorNode] = []
    private(set) var expandedGroupIDs: Set<String> = []
    @ObservationIgnored private var cachedTrees: [String: [MenuEditorNode]] = [:]

    var items: [MenuItemConfig] { nodes.map(\.item) }

    var visibleRows: [MenuEditorRow] {
        var rows: [MenuEditorRow] = []
        for (topLevel, node) in nodes.enumerated() {
            rows.append(MenuEditorRow(id: node.id, nodeID: node.id, position: .init(topLevel: topLevel), item: node.item))
            guard let groupID = node.value.groupID, expandedGroupIDs.contains(groupID) else { continue }
            for (child, childNode) in node.children.enumerated() {
                rows.append(MenuEditorRow(id: childNode.id, nodeID: childNode.id, position: .init(topLevel: topLevel, child: child), item: childNode.item))
            }
            if node.children.allSatisfy({ $0.value.kind == .separator }) {
                rows.append(MenuEditorRow(id: node.emptyRowID, nodeID: node.id, position: nil, item: node.item))
            }
        }
        return rows
    }

    func isReadOnly(using config: RightHandConfig) -> Bool {
        scene.map { config.menu.scenes[$0] == nil } ?? false
    }

    func selectScene(_ scene: MenuScene?, using config: RightHandConfig) {
        cachedTrees[cacheKey] = nodes
        self.scene = scene
        let newItems = scene.map { config.menu.items(for: $0) } ?? config.menu.items
        if let cached = cachedTrees[cacheKey], cached.map(\.item) == newItems {
            nodes = cached
        } else {
            nodes = newItems.map { MenuEditorNode(item: $0) }
        }
        selectedID = nil
    }

    func synchronize(using config: RightHandConfig) {
        let saved = scene.map { config.menu.items(for: $0) } ?? config.menu.items
        guard items != saved else { return }
        nodes = saved.map { MenuEditorNode(item: $0) }
        cachedTrees[cacheKey] = nodes
        selectedID = nil
    }

    func position(for id: UUID) -> MenuPosition? {
        for (topLevel, node) in nodes.enumerated() {
            if node.id == id { return MenuPosition(topLevel: topLevel) }
            if let child = node.children.firstIndex(where: { $0.id == id }) {
                return MenuPosition(topLevel: topLevel, child: child)
            }
        }
        return nil
    }

    func item(for id: UUID) -> MenuItemConfig? {
        position(for: id).flatMap { MenuEditing.item(at: $0, in: items) }
    }

    func info(for id: UUID, using config: RightHandConfig) -> MenuItemInfo? {
        position(for: id).flatMap { MenuEditing.itemInfo(at: $0, in: items, using: config, scene: scene) }
    }

    @discardableResult func select(_ target: MenuPreviewTarget) -> UUID? {
        func matches(_ item: MenuItemConfig) -> Bool {
            switch target {
            case .action(let action): item.kind == .action(action)
            case .group(let id):
                if item.groupID == id { true }
                else if case .action(let action) = item.kind { action.id == id }
                else { false }
            }
        }
        for node in nodes {
            if matches(node.value) {
                selectedID = node.id
                return node.id
            }
            if let child = node.children.first(where: { matches($0.value) }) {
                if let groupID = node.value.groupID { expandedGroupIDs.insert(groupID) }
                selectedID = child.id
                return child.id
            }
        }
        return nil
    }

    func toggleExpanded(_ id: UUID) {
        guard let item = item(for: id), let groupID = item.groupID else { return }
        if expandedGroupIDs.contains(groupID) {
            let selection = selectedID.flatMap { position(for: $0) }
            let result = MenuEditing.selectionAfterCollapsing(selection, groupIDs: [groupID], in: items)
            selectedID = result.flatMap { nodeID(at: $0) }
            expandedGroupIDs.remove(groupID)
        } else {
            expandedGroupIDs.insert(groupID)
        }
    }

    func expandAll() {
        expandedGroupIDs.formUnion(items.compactMap(\.groupID))
    }

    func collapseAll() {
        let groups = Set(items.compactMap(\.groupID))
        let result = MenuEditing.selectionAfterCollapsing(selectedID.flatMap { position(for: $0) }, groupIDs: groups, in: items)
        selectedID = result.flatMap { nodeID(at: $0) }
        expandedGroupIDs.subtract(groups)
    }

    @discardableResult func toggle(_ id: UUID) -> Bool {
        guard let position = position(for: id) else { return false }
        let original = items
        return finish(MenuEditing.toggling(at: position, in: original), original: original)
    }

    @discardableResult func changeTitle(_ title: String, for id: UUID, using config: RightHandConfig) -> Bool {
        guard let position = position(for: id) else { return false }
        let original = items
        return finish(MenuEditing.changingTitle(title, at: position, in: original, using: config), original: original)
    }

    @discardableResult func changeSymbol(_ symbol: String, for id: UUID) -> Bool {
        guard let position = position(for: id) else { return false }
        let original = items
        return finish(MenuEditing.changingSymbol(symbol, at: position, in: original), original: original)
    }

    @discardableResult func applyCreatedGroup(_ result: MenuEditResult) -> Bool {
        let original = items
        guard result.items != original, let insertion = result.selection, insertion.child == nil,
              let group = MenuEditing.item(at: insertion, in: result.items), group.isGroup else { return false }
        let allNodes = nodes.flatMap { [$0] + $0.children }
        let movingNodes = group.children.compactMap { item -> MenuEditorNode? in
            guard case .action(let action) = item.kind else { return nil }
            return allNodes.first { $0.value.kind == .action(action) }
        }
        guard movingNodes.count == group.children.count else { return false }

        for node in movingNodes {
            if let source = position(for: node.id) { _ = takeNode(at: source) }
        }
        var newGroup = MenuEditorNode(item: group)
        newGroup.children = movingNodes
        insert(newGroup, at: insertion)
        return finish(result, original: original)
    }

    @discardableResult func add(_ kind: MenuItemConfig.Kind, after id: UUID?, using config: RightHandConfig) -> Bool {
        let original = items
        let result = MenuEditing.adding(kind, after: id.flatMap { position(for: $0) }, to: original, using: config)
        guard result.items != original, let insertion = result.selection,
              let item = MenuEditing.item(at: insertion, in: result.items) else { return false }
        insert(MenuEditorNode(item: item), at: insertion)
        return finish(result, original: original)
    }

    @discardableResult func remove(_ id: UUID) -> Bool {
        guard let source = position(for: id) else { return false }
        let original = items
        let result = MenuEditing.removing(at: source, from: original)
        _ = takeNode(at: source)
        return finish(result, original: original)
    }

    @discardableResult func move(_ id: UUID, direction: MenuMoveDirection) -> Bool {
        guard let source = position(for: id) else { return false }
        let original = items
        let result = MenuEditing.moving(source, direction: direction, in: original)
        return finishMove(result, source: source, original: original)
    }

    @discardableResult func relocate(_ id: UUID, to location: MenuLocation) -> Bool {
        guard let source = position(for: id) else { return false }
        let original = items
        let result = MenuEditing.relocating(source, to: location, in: original)
        return finishMove(result, source: source, original: original)
    }

    @discardableResult func drag(_ id: UUID, destination: Int) -> Bool {
        guard let source = position(for: id) else { return false }
        let rows = visibleRows
        let positions = rows.compactMap(\.position)
        guard let sourceIndex = positions.firstIndex(of: source) else { return false }
        let itemDestination = rows.prefix(max(0, min(destination, rows.count))).filter { !$0.isEmptyHint }.count
        let original = items
        let result = MenuEditing.dragging(original, visibleRows: positions, sourceIndex: sourceIndex, destination: itemDestination)
        return finishMove(result, source: source, original: original)
    }

    private var cacheKey: String { scene?.rawValue ?? "common" }

    private func nodeID(at position: MenuPosition) -> UUID? {
        guard nodes.indices.contains(position.topLevel) else { return nil }
        if let child = position.child {
            guard nodes[position.topLevel].children.indices.contains(child) else { return nil }
            return nodes[position.topLevel].children[child].id
        }
        return nodes[position.topLevel].id
    }

    private func takeNode(at position: MenuPosition) -> MenuEditorNode {
        if let child = position.child { return nodes[position.topLevel].children.remove(at: child) }
        return nodes.remove(at: position.topLevel)
    }

    private func insert(_ node: MenuEditorNode, at position: MenuPosition) {
        if let child = position.child { nodes[position.topLevel].children.insert(node, at: child) }
        else { nodes.insert(node, at: position.topLevel) }
    }

    private func finishMove(_ result: MenuEditResult, source: MenuPosition, original: [MenuItemConfig]) -> Bool {
        guard let destination = result.selection else { return false }
        if destination != source {
            let node = takeNode(at: source)
            insert(node, at: destination)
        }
        return finish(result, original: original)
    }

    private func finish(_ result: MenuEditResult, original: [MenuItemConfig]) -> Bool {
        for index in nodes.indices {
            nodes[index].value = result.items[index]
            for child in nodes[index].children.indices {
                nodes[index].children[child].value = result.items[index].children[child]
            }
        }
        selectedID = result.selection.flatMap { nodeID(at: $0) }
        if let groupID = result.expandedGroupID { expandedGroupIDs.insert(groupID) }
        cachedTrees[cacheKey] = nodes
        return result.items != original
    }
}
