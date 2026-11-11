import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct MenuDraggingTests {
    private let first = MenuItemConfig(kind: .action(.copyPath))
    private let last = MenuItemConfig(kind: .action(.openInEditor))
    private let childA = MenuItemConfig(kind: .action(.copyPathAs(.fullPath)))
    private let childB = MenuItemConfig(kind: .separator)
    private let childC = MenuItemConfig(kind: .action(.copyPathAs(.name)), enabled: false, title: "文件名", symbol: "tag")

    private var items: [MenuItemConfig] {
        [first, MenuItemConfig(kind: .group(.copyPathAs), children: [childA, childB, childC]), last]
    }

    private var expanded: [MenuPosition] {
        [.init(topLevel: 0), .init(topLevel: 1), .init(topLevel: 1, child: 0),
         .init(topLevel: 1, child: 1), .init(topLevel: 1, child: 2), .init(topLevel: 2)]
    }

    @Test func topLevelDropCountsOnlyTopLevelRows() {
        let result = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: 0, destination: 4)
        #expect(result.items == [items[1], first, last])
        #expect(result.selection == MenuPosition(topLevel: 1))
        #expect(result.items[0].children == items[1].children)
    }

    @Test func draggingExpandedGroupMovesAllItsChildren() {
        let result = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: 1, destination: expanded.count)
        #expect(result.items == [first, last, items[1]])
        #expect(result.selection == MenuPosition(topLevel: 2))
    }

    @Test func dropInsideDraggedGroupsOwnChildrenDoesNotMoveIt() {
        let result = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: 1, destination: 4)
        #expect(result.items == items)
        #expect(result.selection == MenuPosition(topLevel: 1))
    }

    @Test func collapsedGroupsDoNotChangeTopLevelOrdering() {
        let visible: [MenuPosition] = [.init(topLevel: 0), .init(topLevel: 1), .init(topLevel: 2)]
        let result = MenuEditing.dragging(items, visibleRows: visible, sourceIndex: 2, destination: 0)
        #expect(result.items == [last, first, items[1]])
        #expect(result.selection == MenuPosition(topLevel: 0))
    }

    @Test func childCanMoveDownWithinItsGroup() {
        let result = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: 2, destination: 5)
        #expect(result.items[1].children == [childB, childC, childA])
        #expect(result.items[0] == first)
        #expect(result.items[2] == last)
        #expect(result.selection == MenuPosition(topLevel: 1, child: 2))
        #expect(result.expandedGroupID == "copyPathAs")
    }

    @Test func childCanMoveUpWithinItsGroup() {
        let result = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: 4, destination: 2)
        #expect(result.items[1].children == [childC, childA, childB])
        #expect(result.selection == MenuPosition(topLevel: 1, child: 0))
    }

    @Test func separatorDroppedBeforeItsGroupStaysAtGroupStart() {
        let result = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: 3, destination: 0)
        #expect(result.items[1].children == [childB, childA, childC])
        #expect(result.items[0] == first)
        #expect(result.items[2] == last)
        #expect(result.selection == MenuPosition(topLevel: 1, child: 0))
    }

    @Test func childDroppedInAnotherGroupStaysInOriginalGroup() {
        let other = MenuItemConfig(kind: .group(.new))
        let menu = items + [other]
        let visible = expanded + [MenuPosition(topLevel: 3), MenuPosition(topLevel: 3, child: 0),
                                  MenuPosition(topLevel: 3, child: 1), MenuPosition(topLevel: 3, child: 2)]
        let result = MenuEditing.dragging(menu, visibleRows: visible, sourceIndex: 2, destination: visible.count - 1)
        #expect(result.items[1].children == [childB, childC, childA])
        #expect(result.items[3] == other)
        #expect(result.selection == MenuPosition(topLevel: 1, child: 2))
    }

    @Test func adjacentDropKeepsOrderAndSelection() {
        let result = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: 3, destination: 4)
        #expect(result.items == items)
        #expect(result.selection == MenuPosition(topLevel: 1, child: 1))
    }

    @Test func staleSourceDoesNotChangeTheMenu() {
        let missingRow = MenuEditing.dragging(items, visibleRows: expanded, sourceIndex: expanded.count, destination: 0)
        #expect(missingRow.items == items)
        #expect(missingRow.selection == nil)
        let stale = MenuEditing.dragging(items, visibleRows: [.init(topLevel: 20)], sourceIndex: 0, destination: 0)
        #expect(stale.items == items)
        #expect(stale.selection == nil)
    }
}
