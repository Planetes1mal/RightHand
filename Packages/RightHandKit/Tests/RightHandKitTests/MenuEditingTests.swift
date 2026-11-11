import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct MenuEditingTests {
    private let config = RightHandConfig(copyPath: CopyPathSettings(customFormats: [
        CustomCopyFormat(id: "markdown", name: "Markdown 链接", template: "[{name}]({path})"),
    ]))
    private let separator = MenuItemConfig(kind: .separator)

    private func action(_ action: MenuAction, enabled: Bool = true) -> MenuItemConfig {
        MenuItemConfig(kind: .action(action), enabled: enabled)
    }

    private func group(_ group: MenuGroup, _ children: [MenuItemConfig]) -> MenuItemConfig {
        MenuItemConfig(kind: .group(group), children: children)
    }

    @Test func groupCheckboxIgnoresSeparatorsAndTogglesAllActions() {
        let mixed = group(.copyPathAs, [action(.copyPathAs(.name)), separator, action(.copyCustom("markdown"), enabled: false)])
        #expect(MenuEditing.checkState(of: mixed) == .mixed)
        let on = MenuEditing.toggling(at: MenuPosition(topLevel: 0), in: [mixed])
        #expect(MenuEditing.checkState(of: on.items[0]) == .on)
        #expect(on.items[0].children[1] == separator)
        let off = MenuEditing.toggling(at: MenuPosition(topLevel: 0), in: on.items)
        #expect(MenuEditing.checkState(of: off.items[0]) == .off)
        #expect(!off.items[0].children[0].enabled)
        #expect(!off.items[0].children[2].enabled)
    }

    @Test func emptyGroupAndSeparatorDoNotChangeWhenToggled() {
        for empty in [group(.new, []), group(.new, [separator])] {
            #expect(MenuEditing.checkState(of: empty) == .off)
            #expect(MenuEditing.toggling(at: MenuPosition(topLevel: 0), in: [empty]).items == [empty])
        }
        #expect(MenuEditing.checkState(of: separator) == nil)
        #expect(MenuEditing.toggling(at: MenuPosition(topLevel: 0), in: [separator]).items == [separator])
        let disabled = action(.copyPath, enabled: false)
        #expect(MenuEditing.toggling(at: MenuPosition(topLevel: 0), in: [disabled]).items[0].enabled)
    }

    @Test func addCandidatesHaveRequiredOrderFullTitlesAndNoExistingActions() {
        let items = [group(.copyPathAs, [action(.copyPathAs(.name), enabled: false)]), action(.openInEditor)]
        let sections = MenuEditing.addCandidates(in: items, using: config)
        #expect(sections.map(\.title) == ["分组", "复制路径", "打开", "新建", "文件归档", "其他"])
        let candidates = sections.flatMap(\.candidates)
        #expect(!candidates.contains { $0.kind == .group(.copyPathAs) })
        #expect(!candidates.contains { $0.kind == .action(.copyPathAs(.name)) })
        #expect(!candidates.contains { $0.kind == .action(.openInEditor) })
        #expect(candidates.first { $0.kind == .action(.copyPathAs(.fullPath)) }?.title == "复制完整路径")
        #expect(candidates.first { $0.kind == .action(.copyCustom("markdown")) }?.title == "复制 Markdown 链接")
        #expect(candidates.first { $0.kind == .action(.newFolder) }?.title == "新建文件夹")
    }

    @Test func noCandidatesWhenEveryGroupAndActionExists() {
        let items = MenuConfig.default.items + [action(.copyCustom("markdown"))]
        #expect(MenuEditing.addCandidates(in: items, using: config).isEmpty)
    }

    @Test func addingActionUsesSelectionLayerAndExpandsSelectedGroup() {
        let items = [action(.copyPath), group(.new, [action(.newFolder)])]
        let tail = MenuEditing.adding(.action(.openInEditor), after: nil, to: items, using: config)
        #expect(tail.selection == MenuPosition(topLevel: 2))
        #expect(tail.items.last?.kind == .action(.openInEditor))
        let afterTop = MenuEditing.adding(.action(.openInEditor), after: MenuPosition(topLevel: 0), to: items, using: config)
        #expect(afterTop.items[1].kind == .action(.openInEditor))
        let inGroup = MenuEditing.adding(.action(.openInEditor), after: MenuPosition(topLevel: 1), to: items, using: config)
        #expect(inGroup.selection == MenuPosition(topLevel: 1, child: 1))
        #expect(inGroup.expandedGroupID == "new")
        #expect(inGroup.items[1].children.last?.kind == .action(.openInEditor))
        let afterChild = MenuEditing.adding(.action(.openInEditor), after: MenuPosition(topLevel: 1, child: 0), to: items, using: config)
        #expect(afterChild.selection == MenuPosition(topLevel: 1, child: 1))
        #expect(afterChild.items[1].children.last?.kind == .action(.openInEditor))
    }

    @Test func addingSeparatorAfterGroupStaysTopLevelButAfterChildStaysInside() {
        let items = [group(.new, [action(.newFolder)]), action(.copyPath)]
        let afterGroup = MenuEditing.adding(.separator, after: MenuPosition(topLevel: 0), to: items, using: config)
        #expect(afterGroup.selection == MenuPosition(topLevel: 1))
        #expect(afterGroup.items[1].kind == .separator)
        #expect(afterGroup.items[0].children.count == 1)
        let afterChild = MenuEditing.adding(.separator, after: MenuPosition(topLevel: 0, child: 0), to: items, using: config)
        #expect(afterChild.selection == MenuPosition(topLevel: 0, child: 1))
        #expect(afterChild.items[0].children.last?.kind == .separator)
    }

    @Test func readdingBuiltInGroupUsesDefaultChildrenWithoutDuplicatingActions() {
        let items = [group(.new, [action(.copyPathAs(.name))]), action(.copyPathAs(.fullPath))]
        let result = MenuEditing.adding(.group(.copyPathAs), after: MenuPosition(topLevel: 0, child: 0), to: items, using: config)
        #expect(result.selection == MenuPosition(topLevel: 1))
        #expect(result.items[1].kind == .group(.copyPathAs))
        #expect(result.items[1].children.map(\.kind) == PathFormat.allCases.filter { $0 != .name && $0 != .fullPath }.map { .action(.copyPathAs($0)) })
        #expect(!result.items[1].children.contains { $0.kind == .action(.copyCustom("markdown")) })
        let duplicate = MenuEditing.adding(.action(.copyPathAs(.name)), after: nil, to: items, using: config)
        #expect(duplicate.items == items)
        let duplicateGroup = MenuEditing.adding(.group(.new), after: nil, to: items, using: config)
        #expect(duplicateGroup.items == items)
    }

    @Test func removingGroupRemovesItsChildrenAndClearsSelection() {
        let items = [action(.copyPath), group(.copyPathAs, [action(.copyPathAs(.name)), action(.copyCustom("markdown"))])]
        let removed = MenuEditing.removing(at: MenuPosition(topLevel: 1), from: items)
        #expect(removed.items == [action(.copyPath)])
        #expect(removed.selection == nil)
        let available = MenuEditing.addCandidates(in: removed.items, using: config).flatMap(\.candidates)
        #expect(available.contains { $0.kind == .action(.copyCustom("markdown")) })
        let child = MenuEditing.removing(at: MenuPosition(topLevel: 1, child: 0), from: items)
        #expect(child.items[1].children == [action(.copyCustom("markdown"))])
        #expect(child.selection == nil)
    }

    @Test func movingUpDownStaysInSameLayerAndStopsAtEnds() {
        let items = [action(.copyPath), group(.new, [action(.newFolder), separator, action(.newFile(.markdown))])]
        let moved = MenuEditing.moving(MenuPosition(topLevel: 1, child: 0), direction: .down, in: items)
        #expect(moved.items[1].children.map(\.kind) == [.separator, .action(.newFolder), .action(.newFile(.markdown))])
        #expect(moved.selection == MenuPosition(topLevel: 1, child: 1))
        #expect(MenuEditing.moving(MenuPosition(topLevel: 1, child: 0), direction: .up, in: items).items == items)
        #expect(MenuEditing.moving(MenuPosition(topLevel: 1, child: 2), direction: .down, in: items).items == items)
        let top = MenuEditing.moving(MenuPosition(topLevel: 1), direction: .up, in: items)
        #expect(top.items[0] == items[1])
        #expect(top.selection == MenuPosition(topLevel: 0))
    }

    @Test func relocatingToTopLevelInsertsAfterFormerGroup() {
        let items = [group(.copyPathAs, [action(.copyPathAs(.name)), separator]), action(.copyPath)]
        let result = MenuEditing.relocating(MenuPosition(topLevel: 0, child: 0), to: .topLevel, in: items)
        #expect(result.items.map(\.kind) == [.group(.copyPathAs), .action(.copyPathAs(.name)), .action(.copyPath)])
        #expect(result.items[0].children == [separator])
        #expect(result.selection == MenuPosition(topLevel: 1))
    }

    @Test func relocatingToGroupHandlesSourceBeforeTargetAndAppends() {
        let items = [action(.copyPathAs(.name)), group(.new, [action(.newFolder)]), action(.copyPath)]
        let result = MenuEditing.relocating(MenuPosition(topLevel: 0), to: .group(id: "new"), in: items)
        #expect(result.items.count == 2)
        #expect(result.items[0].children.map(\.kind) == [.action(.newFolder), .action(.copyPathAs(.name))])
        #expect(result.selection == MenuPosition(topLevel: 0, child: 1))
        #expect(result.expandedGroupID == "new")
        #expect(MenuEditing.relocating(MenuPosition(topLevel: 1), to: .group(id: "new"), in: items).items == items)
    }

    @Test func relocatingBetweenGroupsKeepsEmptySourceAndMovesSeparators() {
        let items = [group(.copyPathAs, [separator]), group(.new, [action(.newFolder)])]
        let result = MenuEditing.relocating(MenuPosition(topLevel: 0, child: 0), to: .group(id: "new"), in: items)
        #expect(result.items[0].children.isEmpty)
        #expect(result.items[1].children.last?.kind == .separator)
        #expect(result.selection == MenuPosition(topLevel: 1, child: 1))
        #expect(MenuEditing.relocating(MenuPosition(topLevel: 1, child: 0), to: .group(id: "new"), in: items).items == items)
    }

    @Test func titleChangesNormalizeAgainstDefaultInCurrentLocation() {
        let items = [group(.copyPathAs, [action(.copyPathAs(.name))]), action(.copyPathAs(.fullPath))]
        let child = MenuPosition(topLevel: 0, child: 0)
        let renamed = MenuEditing.changingTitle("文件名", at: child, in: items, using: config)
        #expect(renamed.items[0].children[0].title == "文件名")
        #expect(MenuEditing.changingTitle("名称", at: child, in: renamed.items, using: config).items[0].children[0].title == nil)
        #expect(MenuEditing.changingTitle("复制完整路径", at: MenuPosition(topLevel: 1), in: items, using: config).items[1].title == nil)
        let custom = [MenuItemConfig(kind: .customGroup(id: "custom"), title: "常用", children: [])]
        #expect(MenuEditing.changingTitle("未命名分组", at: MenuPosition(topLevel: 0), in: custom, using: config).items[0].title == "未命名分组")
        #expect(MenuEditing.changingTitle("", at: MenuPosition(topLevel: 0), in: custom, using: config).items[0].title == nil)
    }

    @Test func symbolChangesDistinguishDefaultAndNoIcon() {
        let items = [action(.copyPath)]
        let none = MenuEditing.changingSymbol("", at: MenuPosition(topLevel: 0), in: items)
        #expect(none.items[0].symbol == "")
        #expect(none.items[0].resolvedSymbol == "")
        let restored = MenuEditing.changingSymbol("doc.on.clipboard", at: MenuPosition(topLevel: 0), in: none.items)
        #expect(restored.items[0].symbol == nil)
        let format = [action(.copyPathAs(.name))]
        #expect(MenuEditing.changingSymbol("", at: MenuPosition(topLevel: 0), in: format).items[0].symbol == nil)
    }

    @Test func itemInfoUsesParentTitlesAndExplainsCopyFormats() throws {
        let items = [MenuItemConfig(kind: .group(.copyPathAs), title: "复制成", children: [
            action(.copyPathAs(.name)), separator, action(.copyCustom("markdown"), enabled: false),
        ])]
        let info = try #require(MenuEditing.itemInfo(at: MenuPosition(topLevel: 0, child: 0), in: items, using: config))
        #expect(info.title == "名称")
        #expect(info.defaultTitle == "名称")
        #expect(info.detail == "复制格式，在「复制成」里")
        #expect(info.location == .group(id: "copyPathAs"))
        #expect(info.isCopyFormat)
        #expect(!info.canMoveUp && info.canMoveDown)
        let groupInfo = try #require(MenuEditing.itemInfo(at: MenuPosition(topLevel: 0), in: items, using: config))
        #expect(groupInfo.detail == "内置分组，2 项，关掉了 1 项")
        #expect(groupInfo.checkState == .mixed)
        let separatorInfo = try #require(MenuEditing.itemInfo(at: MenuPosition(topLevel: 0, child: 1), in: items, using: config))
        #expect(separatorInfo.detail == "分隔线，在「复制成」里")
    }

    @Test func sceneWarningsDescribeApplicabilityInsteadOfEnabledState() {
        let items = [group(.new, [action(.newFolder, enabled: false)]), action(.copyPath, enabled: false), group(.more, [])]
        let position = MenuPosition(topLevel: 0)
        #expect(MenuEditing.itemInfo(at: position, in: items, using: config, scene: .file)?.sceneWarning == "「文件」场景下不会显示：新建只在文件夹和空白处出现。")
        #expect(MenuEditing.itemInfo(at: position, in: items, using: config, scene: .folder)?.sceneWarning == nil)
        #expect(MenuEditing.itemInfo(at: position, in: items, using: config)?.sceneWarning == nil)
        #expect(MenuEditing.itemInfo(at: MenuPosition(topLevel: 1), in: items, using: config, scene: .file)?.sceneWarning == nil)
        #expect(MenuEditing.itemInfo(at: MenuPosition(topLevel: 2), in: items, using: config, scene: .file)?.sceneWarning == nil)
        let mixed = [group(.new, [action(.newFolder), action(.copyPath)])]
        #expect(MenuEditing.itemInfo(at: position, in: mixed, using: config, scene: .file)?.sceneWarning == nil)
    }

    @Test func addDestinationAndLocationOptionsUseCurrentGroupNames() {
        let items = [action(.copyPath), MenuItemConfig(kind: .customGroup(id: "custom"), title: "常用", children: [action(.openInEditor)])]
        #expect(MenuEditing.addDestinationDescription(selection: nil, in: items, using: config) == "会加到一级菜单。")
        #expect(MenuEditing.addDestinationDescription(selection: MenuPosition(topLevel: 1), in: items, using: config) == "会加到「常用」里。")
        #expect(MenuEditing.addDestinationDescription(selection: MenuPosition(topLevel: 1, child: 0), in: items, using: config) == "会加到「常用」里。")
        #expect(MenuEditing.locationOptions(in: items, using: config).map(\.title) == ["一级菜单", "常用"])
        #expect(MenuEditing.locationOptions(in: items, using: config).last?.location == .group(id: "custom"))
    }

    @Test func visiblePositionsCountsAndCollapseSelectionHandleGroups() {
        let items = [separator, group(.new, [action(.newFolder), separator]), action(.copyPath)]
        #expect(MenuEditing.positions(in: items) == [
            MenuPosition(topLevel: 0), MenuPosition(topLevel: 1), MenuPosition(topLevel: 1, child: 0),
            MenuPosition(topLevel: 1, child: 1), MenuPosition(topLevel: 2),
        ])
        #expect(MenuEditing.topLevelCount(in: items) == 2)
        let selected = MenuPosition(topLevel: 1, child: 0)
        #expect(MenuEditing.selectionAfterCollapsing(selected, groupIDs: ["new"], in: items) == MenuPosition(topLevel: 1))
        #expect(MenuEditing.selectionAfterCollapsing(selected, groupIDs: ["more"], in: items) == selected)
        #expect(MenuEditing.item(at: MenuPosition(topLevel: 0, child: 0), in: items) == nil)
        #expect(MenuEditing.item(at: MenuPosition(topLevel: 99), in: items) == nil)
    }
}
