import Testing
@testable import RightHandKit

struct MenuLayoutTests {
    private func actions(in entries: [MenuEntry]) -> [MenuAction] {
        entries.flatMap { entry -> [MenuAction] in
            switch entry {
            case .action(let action): [action]
            case .submenu(_, _, let children): actions(in: children)
            case .separator: []
            }
        }
    }

    @Test(arguments: [
        (MenuContext.items, [ItemKind.file], false),
        (.items, [.folder], true),
        (.items, [.file, .folder], false),
        (.items, [.folder, .folder], false),
        (.items, [], false),
        (.container, [], true),
        (.sidebar, [], true),
        (.toolbar, [.file], false),
        (.toolbar, [.folder], true),
        (.toolbar, [.folder, .folder], false),
        (.toolbar, [], false),
    ])
    func visibilityMatchesContext(context: MenuContext, kinds: [ItemKind], showsNew: Bool) {
        let selection = MenuSelection(context: context, itemKinds: kinds)
        let entries = MenuLayout.entries(for: selection, config: RightHandConfig())
        let found = actions(in: entries)
        let newActions = [MenuAction.newFolder] + FileTemplate.allCases.map(MenuAction.newFile)
        #expect(newActions.allSatisfy { found.contains($0) == showsNew })
        #expect(Set(found) == Set(MenuAction.all.filter { !newActions.contains($0) || showsNew }))
        #expect(entries.contains { if case .submenu("新建", _, _) = $0 { true } else { false } } == showsNew)
    }

    @Test func defaultMenuHasExpectedOrder() {
        let entries = MenuLayout.entries(for: MenuSelection(context: .container, itemKinds: []), config: RightHandConfig())
        #expect(entries == [
            .action(.copyPath),
            .submenu(title: "复制路径为", symbol: "doc.on.doc", entries: PathFormat.allCases.map { .action(.copyPathAs($0)) }),
            .action(.openInTerminal),
            .action(.openInEditor),
            .submenu(title: "新建", symbol: "plus.square.on.square", entries: [.action(.newFolder), .action(.newFile(.markdown)), .action(.newFile(.word))]),
            .submenu(title: "右手", symbol: "hand.point.up.left", entries: [.action(.agentSelfTest)]),
        ])
    }

    @Test func disabledEntriesAndEmptyGroupsDisappear() {
        let config = RightHandConfig(menu: MenuConfig(items: [
            MenuItemConfig(kind: .action(.copyPath), enabled: false),
            MenuItemConfig(kind: .group(.copyPathAs), enabled: false),
            MenuItemConfig(kind: .group(.new)),
            MenuItemConfig(kind: .action(.newFolder)),
            MenuItemConfig(kind: .group(.more)),
        ]))
        let entries = MenuLayout.entries(for: MenuSelection(context: .items, itemKinds: [.file]), config: config)
        #expect(entries == [.submenu(title: "右手", symbol: "hand.point.up.left", entries: [.action(.agentSelfTest)])])
    }

    @Test func cleansSeparatorsAfterFiltering() {
        let config = RightHandConfig(menu: MenuConfig(items: [
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .group(.new)),
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .action(.openInEditor)),
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .action(.copyPath), enabled: false),
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .action(.openInTerminal)),
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .separator),
        ]))
        let entries = MenuLayout.entries(for: MenuSelection(context: .items, itemKinds: [.file]), config: config)
        #expect(entries == [.action(.openInEditor), .separator, .action(.openInTerminal)])
    }

    @Test func onlySeparatorsProduceEmptyMenu() {
        let config = RightHandConfig(menu: MenuConfig(items: [MenuItemConfig(kind: .separator), MenuItemConfig(kind: .separator)]))
        #expect(MenuLayout.entries(for: MenuSelection(context: .container, itemKinds: []), config: config).isEmpty)
    }

    @Test(arguments: MenuAction.all)
    func everyActionHasExpectedPresentation(action: MenuAction) {
        #expect(!action.title.isEmpty)
        if case .copyPathAs = action {
            #expect(action.symbol.isEmpty)
        } else {
            #expect(!action.symbol.isEmpty)
        }
    }
}
