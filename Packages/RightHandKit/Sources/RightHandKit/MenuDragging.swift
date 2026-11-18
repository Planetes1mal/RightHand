public extension MenuEditing {
    static func dragging(
        _ items: [MenuItemConfig],
        visibleRows: [MenuPosition],
        sourceIndex: Int,
        destination: Int
    ) -> MenuEditResult {
        guard visibleRows.indices.contains(sourceIndex) else {
            return MenuEditResult(items: items, selection: nil)
        }
        let source = visibleRows[sourceIndex]
        guard item(at: source, in: items) != nil else {
            return MenuEditResult(items: items, selection: nil)
        }
        let precedingRows = visibleRows.prefix(max(0, min(destination, visibleRows.count)))
        var result = items

        if let child = source.child {
            let precedingCount = precedingRows.filter { $0.topLevel == source.topLevel && $0.child != nil }.count
            var children = result[source.topLevel].children
            let moved = children.remove(at: child)
            let insertion = min(children.count, precedingCount - (child < precedingCount ? 1 : 0))
            children.insert(moved, at: insertion)
            result[source.topLevel].children = children
            return MenuEditResult(
                items: result,
                selection: MenuPosition(topLevel: source.topLevel, child: insertion),
                expandedGroupID: result[source.topLevel].groupID
            )
        }

        let precedingCount = precedingRows.filter { $0.child == nil }.count
        let moved = result.remove(at: source.topLevel)
        let insertion = min(result.count, precedingCount - (source.topLevel < precedingCount ? 1 : 0))
        result.insert(moved, at: insertion)
        return MenuEditResult(items: result, selection: MenuPosition(topLevel: insertion))
    }
}
