import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct MenuGroupingTests {
    private let newID = "574DAB20-5361-42C2-9F75-5E13FC36044A"

    @Test func candidatesFollowMenuOrderAndKeepCurrentTitlesAndLocations() {
        let items = [
            MenuItemConfig(kind: .action(.copyPath), enabled: false),
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .group(.copyPathAs), title: "路径格式", children: [
                MenuItemConfig(kind: .action(.copyPathAs(.name))),
                MenuItemConfig(kind: .separator),
                MenuItemConfig(kind: .action(.copyPathAs(.fullPath)), title: "绝对路径"),
            ]),
            MenuItemConfig(kind: .customGroup(id: "existing"), title: "常用", children: [
                MenuItemConfig(kind: .action(.newFolder)),
            ]),
        ]
        let candidates = MenuEditing.newGroupCandidates(in: items, using: RightHandConfig())
        #expect(candidates.map(\.action) == [.copyPath, .copyPathAs(.name), .copyPathAs(.fullPath), .newFolder])
        #expect(candidates.map(\.title) == ["复制路径", "名称", "绝对路径", "新建文件夹"])
        #expect(candidates.map(\.locationTitle) == ["一级菜单", "路径格式", "路径格式", "常用"])
        #expect(candidates.map(\.position) == [.init(topLevel: 0), .init(topLevel: 2, child: 0),
                                              .init(topLevel: 2, child: 2), .init(topLevel: 3, child: 0)])
    }

    @Test func firstTopLevelActionSetsGroupPositionAndMenuOrderSetsChildren() {
        let retained = MenuItemConfig(kind: .action(.openInTerminal))
        let first = MenuItemConfig(kind: .action(.copyPath), enabled: false, title: "我的路径", symbol: "star")
        let child = MenuItemConfig(kind: .action(.copyPathAs(.name)))
        let last = MenuItemConfig(kind: .action(.openInEditor))
        let originalGroup = MenuItemConfig(kind: .group(.copyPathAs), children: [child])
        let items = [retained, first, originalGroup, last]
        let result = MenuEditing.creatingGroup(
            in: items,
            selected: [.init(topLevel: 3), .init(topLevel: 2, child: 0), .init(topLevel: 1)],
            title: "  常用  ", symbol: "bolt", id: newID
        )
        #expect(result.items.count == 3)
        #expect(result.items[0] == retained)
        #expect(result.items[1] == MenuItemConfig(kind: .customGroup(id: newID), title: "常用", symbol: "bolt", children: [first, child, last]))
        #expect(result.items[2].kind == originalGroup.kind)
        #expect(result.items[2].children.isEmpty)
        #expect(result.selection == MenuPosition(topLevel: 1))
        #expect(result.expandedGroupID == newID)
    }

    @Test func firstChildPlacesNewGroupAfterItsOriginalGroup() {
        let first = MenuItemConfig(kind: .action(.copyPathAs(.fullPath)))
        let second = MenuItemConfig(kind: .action(.copyPathAs(.name)))
        let separator = MenuItemConfig(kind: .separator)
        let terminal = MenuItemConfig(kind: .action(.openInTerminal))
        let more = MenuItemConfig(kind: .group(.more))
        let items = [MenuItemConfig(kind: .group(.copyPathAs), children: [first, separator, second]), terminal, more]
        let result = MenuEditing.creatingGroup(
            in: items,
            selected: [.init(topLevel: 1), .init(topLevel: 0, child: 2)],
            title: "常用", symbol: "star", id: newID
        )
        #expect(result.items.count == 3)
        #expect(result.items[0].children == [first, separator])
        #expect(result.items[1].children == [second, terminal])
        #expect(result.items[2] == more)
        #expect(result.selection == MenuPosition(topLevel: 1))
    }

    @Test func emptyOriginalGroupsRemainWhenCombiningTheirActions() {
        let copy = MenuItemConfig(kind: .action(.copyPath))
        let editor = MenuItemConfig(kind: .action(.openInEditor))
        let firstGroup = MenuItemConfig(kind: .customGroup(id: "one"), title: "一", children: [copy])
        let secondGroup = MenuItemConfig(kind: .customGroup(id: "two"), title: "二", children: [editor])
        let result = MenuEditing.creatingGroup(
            in: [firstGroup, secondGroup],
            selected: [.init(topLevel: 1, child: 0), .init(topLevel: 0, child: 0)],
            title: "合并", symbol: "folder", id: newID
        )
        #expect(result.items.map(\.groupID) == ["one", newID, "two"])
        #expect(result.items[0].children.isEmpty)
        #expect(result.items[1].children == [copy, editor])
        #expect(result.items[2].children.isEmpty)
    }

    @Test func selectingLastGroupsChildAppendsNewGroup() {
        let first = MenuItemConfig(kind: .action(.copyPath))
        let child = MenuItemConfig(kind: .action(.newFolder))
        let original = MenuItemConfig(kind: .group(.new), children: [child])
        let result = MenuEditing.creatingGroup(
            in: [first, original], selected: [.init(topLevel: 1, child: 0)],
            title: "新建常用", symbol: "folder", id: newID
        )
        #expect(result.items.count == 3)
        #expect(result.items[0] == first)
        #expect(result.items[1].children.isEmpty)
        #expect(result.items[2].children == [child])
        #expect(result.selection == MenuPosition(topLevel: 2))
    }

    @Test func selectionsContainOnlyActionsOnceAndPreserveSeparators() {
        let action = MenuItemConfig(kind: .action(.copyPath))
        let separator = MenuItemConfig(kind: .separator)
        let group = MenuItemConfig(kind: .group(.new))
        let result = MenuEditing.creatingGroup(
            in: [separator, action, group],
            selected: [.init(topLevel: 1), .init(topLevel: 1), .init(topLevel: 0), .init(topLevel: 2)],
            title: "常用", symbol: "star", id: newID
        )
        #expect(result.items == [separator, MenuItemConfig(kind: .customGroup(id: newID), title: "常用", symbol: "star", children: [action]), group])
    }

    @Test func creatingRequiresBothNameAndActions() {
        let items = MenuConfig.default.items
        let blankName = MenuEditing.creatingGroup(in: items, selected: [.init(topLevel: 0)], title: " \n ", symbol: "star", id: newID)
        let noActions = MenuEditing.creatingGroup(in: items, selected: [.init(topLevel: 1)], title: "常用", symbol: "star", id: newID)
        for result in [blankName, noActions] {
            #expect(result.items == items)
            #expect(result.selection == nil)
            #expect(result.expandedGroupID == nil)
        }
    }

    @Test func defaultIDIsUUIDAndMovingUsesFullTitlesInNewGroup() throws {
        let child = MenuItemConfig(kind: .action(.copyPathAs(.name)))
        let result = MenuEditing.creatingGroup(
            in: [MenuItemConfig(kind: .group(.copyPathAs), children: [child])],
            selected: [.init(topLevel: 0, child: 0)], title: "常用", symbol: "star"
        )
        let id = try #require(result.expandedGroupID)
        #expect(UUID(uuidString: id) != nil)
        let config = RightHandConfig(menu: MenuConfig(items: result.items))
        let candidates = MenuEditing.newGroupCandidates(in: result.items, using: config)
        #expect(candidates.first?.title == "复制名称")
        #expect(candidates.first?.locationTitle == "常用")
    }
}
