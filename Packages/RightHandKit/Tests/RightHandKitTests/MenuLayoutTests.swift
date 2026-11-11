import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct MenuLayoutTests {
    private func actions(in entries: [MenuEntry]) -> [MenuAction] {
        entries.flatMap { entry -> [MenuAction] in
            switch entry {
            case .action(let action, _, _): [action]
            case .destination(let operation, _, _, _): [.transfer(operation)]
            case .submenu(_, _, _, let children): actions(in: children)
            case .separator: []
            }
        }
    }

    private func entry(_ action: MenuAction, title: String) -> MenuEntry {
        .action(action, title: title, symbol: action.symbol)
    }

    @Test(arguments: [
        (MenuContext.items, [ItemKind.file], false),
        (.items, [.folder], true),
        (.items, [.file, .folder], false),
        (.items, [.folder, .folder], false),
        (.items, [], true),
        (.container, [], true),
        (.sidebar, [], true),
        (.toolbar, [.file], false),
        (.toolbar, [.folder], true),
        (.toolbar, [.folder, .folder], false),
        (.toolbar, [], true),
    ])
    func visibilityMatchesContext(context: MenuContext, kinds: [ItemKind], showsNew: Bool) {
        let selection = MenuSelection(context: context, itemKinds: kinds)
        let entries = MenuLayout.entries(for: selection, config: RightHandConfig())
        let found = actions(in: entries)
        let newActions = [MenuAction.newFolder] + FileTemplate.allCases.map(MenuAction.newFile)
        #expect(newActions.allSatisfy { found.contains($0) == showsNew })
        let showsTransfers = (context == .items || context == .toolbar) && !kinds.isEmpty
        #expect(Set(found) == Set(MenuAction.all.filter {
            if case .transfer = $0 { return showsTransfers }
            return !newActions.contains($0) || showsNew
        }))
        #expect(entries.contains { if case .submenu("new", _, _, _) = $0 { true } else { false } } == showsNew)
    }

    @Test func defaultMenuHasExpectedOrder() {
        let entries = MenuLayout.entries(for: MenuScene.container.selection, config: RightHandConfig())
        #expect(entries == [
            entry(.copyPath, title: "复制路径"),
            .submenu(id: "copyPathAs", title: "复制路径为", symbol: "doc.on.doc", entries: PathFormat.allCases.map {
                entry(.copyPathAs($0), title: $0.title)
            }),
            entry(.openInTerminal, title: "在终端打开"),
            entry(.openInEditor, title: "用 VS Code 打开"),
            .submenu(id: "new", title: "新建", symbol: "plus.square.on.square", entries: [
                entry(.newFolder, title: "文件夹"),
                entry(.newFile(.markdown), title: "Markdown 文件"),
                entry(.newFile(.word), title: "Word 文档"),
            ]),
            .submenu(id: "more", title: "右手", symbol: "hand.point.up.left", entries: [entry(.agentSelfTest, title: "测试后台服务")]),
        ])
    }

    @Test func disabledEntriesAndEmptyGroupsDisappear() {
        let config = RightHandConfig(menu: MenuConfig(items: [
            MenuItemConfig(kind: .action(.copyPath), enabled: false),
            MenuItemConfig(kind: .group(.copyPathAs), children: [MenuItemConfig(kind: .action(.copyPathAs(.name)), enabled: false)]),
            MenuItemConfig(kind: .group(.new)),
            MenuItemConfig(kind: .customGroup(id: "empty"), children: []),
            MenuItemConfig(kind: .group(.more)),
        ]))
        let entries = MenuLayout.entries(for: MenuScene.file.selection, config: config)
        #expect(entries == [.submenu(id: "more", title: "右手", symbol: "hand.point.up.left", entries: [entry(.agentSelfTest, title: "测试后台服务")])])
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
        let entries = MenuLayout.entries(for: MenuScene.file.selection, config: config)
        #expect(entries == [entry(.openInEditor, title: "用 VS Code 打开"), .separator, entry(.openInTerminal, title: "在终端打开")])
    }

    @Test func cleansGroupSeparatorsAfterFiltering() {
        let config = RightHandConfig(menu: MenuConfig(items: [
            MenuItemConfig(kind: .customGroup(id: "tools"), title: "常用", children: [
                MenuItemConfig(kind: .separator),
                MenuItemConfig(kind: .action(.newFolder)),
                MenuItemConfig(kind: .separator),
                MenuItemConfig(kind: .action(.copyPath)),
                MenuItemConfig(kind: .separator),
                MenuItemConfig(kind: .action(.openInEditor), enabled: false),
                MenuItemConfig(kind: .separator),
                MenuItemConfig(kind: .action(.openInTerminal)),
                MenuItemConfig(kind: .separator),
            ]),
        ]))
        #expect(MenuLayout.entries(for: MenuScene.file.selection, config: config) == [
            .submenu(id: "tools", title: "常用", symbol: "folder", entries: [
                entry(.copyPath, title: "复制路径"), .separator, entry(.openInTerminal, title: "在终端打开"),
            ]),
        ])
    }

    @Test func onlySeparatorsProduceEmptyMenu() {
        let config = RightHandConfig(menu: MenuConfig(items: [
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .group(.more), children: [MenuItemConfig(kind: .separator), MenuItemConfig(kind: .separator)]),
            MenuItemConfig(kind: .separator),
        ]))
        #expect(MenuLayout.entries(for: MenuScene.container.selection, config: config).isEmpty)
    }

    @Test func sceneOverridesReplaceCommonMenuIncludingEmptyMenus() {
        let config = RightHandConfig(menu: MenuConfig(
            items: [MenuItemConfig(kind: .action(.copyPath))],
            scenes: [
                .file: [MenuItemConfig(kind: .action(.openInEditor)), MenuItemConfig(kind: .action(.newFolder))],
                .multiple: [],
            ]
        ))
        #expect(MenuLayout.entries(for: MenuScene.file.selection, config: config) == [entry(.openInEditor, title: "用 VS Code 打开")])
        #expect(MenuLayout.entries(for: MenuScene.multiple.selection, config: config).isEmpty)
        #expect(MenuLayout.entries(for: MenuScene.folder.selection, config: config) == [entry(.copyPath, title: "复制路径")])
        #expect(MenuLayout.entries(for: MenuScene.container.selection, config: config) == [entry(.copyPath, title: "复制路径")])
    }

    @Test(arguments: [
        (MenuAction.copyPathAs(.fullPath), "完整路径", "复制完整路径", MenuGroup.copyPathAs),
        (.copyPathAs(.tildePath), "以 ~ 开头的路径", "复制 ~ 开头的路径", .copyPathAs),
        (.copyPathAs(.name), "名称", "复制名称", .copyPathAs),
        (.copyPathAs(.nameWithoutExtension), "名称（不含扩展名）", "复制名称（不含扩展名）", .copyPathAs),
        (.copyPathAs(.parentPath), "所在文件夹的路径", "复制所在文件夹的路径", .copyPathAs),
        (.copyPathAs(.shellEscaped), "终端里可用的路径（带引号）", "复制带引号的路径", .copyPathAs),
        (.copyPathAs(.fileURL), "文件 URL", "复制文件 URL", .copyPathAs),
        (.copyPathAs(.relativePath), "相对路径", "复制相对路径", .copyPathAs),
        (.newFolder, "文件夹", "新建文件夹", .new),
        (.newFile(.markdown), "Markdown 文件", "新建 Markdown 文件", .new),
        (.newFile(.word), "Word 文档", "新建 Word 文档", .new),
        (.agentSelfTest, "测试后台服务", "测试右手后台服务", .more),
    ])
    func titlesFollowTheirLocation(action: MenuAction, short: String, full: String, originalGroup: MenuGroup) {
        let item = MenuItemConfig(kind: .action(action))
        let custom = MenuItemConfig(kind: .customGroup(id: "custom"), children: [item])
        let own = MenuItemConfig(kind: .group(originalGroup), children: [item])
        let other = MenuItemConfig(kind: .group(originalGroup == .more ? .new : .more), children: [item])
        let selection = MenuScene.container.selection
        #expect(action.title(using: RightHandConfig()) == short)
        #expect(action.fullTitle(using: RightHandConfig()) == full)
        #expect(MenuLayout.entries(for: selection, config: RightHandConfig(menu: MenuConfig(items: [item]))) == [entry(action, title: full)])
        for (group, expected) in [(own, short), (custom, full), (other, full)] {
            let entries = MenuLayout.entries(for: selection, config: RightHandConfig(menu: MenuConfig(items: [group])))
            guard case .submenu(_, _, _, let children) = entries.first else {
                Issue.record("应生成包含动作的分组")
                return
            }
            #expect(children == [entry(action, title: expected)])
        }
    }

    @Test func customTitlesAndSymbolsOverrideDefaults() {
        let config = RightHandConfig(menu: MenuConfig(items: [
            MenuItemConfig(kind: .action(.copyPath), title: "我的路径", symbol: "link"),
            MenuItemConfig(kind: .group(.copyPathAs), title: "复制为", symbol: "", children: [
                MenuItemConfig(kind: .action(.copyPathAs(.name)), title: "取名字", symbol: "tag"),
            ]),
            MenuItemConfig(kind: .customGroup(id: "unnamed"), title: "", children: [
                MenuItemConfig(kind: .action(.openInTerminal), title: "", symbol: ""),
            ]),
        ]))
        #expect(MenuLayout.entries(for: MenuScene.container.selection, config: config) == [
            .action(.copyPath, title: "我的路径", symbol: "link"),
            .submenu(id: "copyPathAs", title: "复制为", symbol: "", entries: [.action(.copyPathAs(.name), title: "取名字", symbol: "tag")]),
            .submenu(id: "unnamed", title: "未命名分组", symbol: "folder", entries: [.action(.openInTerminal, title: "在终端打开", symbol: "")]),
        ])
    }

    @Test func configuredAppNamesAppearInAllLocations() {
        var config = RightHandConfig(menu: MenuConfig(items: [
            MenuItemConfig(kind: .action(.openInTerminal)),
            MenuItemConfig(kind: .customGroup(id: "editor"), title: "编辑", children: [MenuItemConfig(kind: .action(.openInEditor))]),
        ]))
        config.openWith.terminal = AppChoice(bundleID: "com.googlecode.iterm2", name: "iTerm2")
        config.openWith.editor = AppChoice(bundleID: "abnerworks.Typora", name: "Typora")
        #expect(MenuLayout.entries(for: MenuScene.container.selection, config: config) == [
            entry(.openInTerminal, title: "在 iTerm2 中打开"),
            .submenu(id: "editor", title: "编辑", symbol: "folder", entries: [entry(.openInEditor, title: "用 Typora 打开")]),
        ])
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

@Suite(.language(.simplifiedChinese))
struct MenuSceneTests {
    @Test(arguments: [
        (MenuContext.items, [ItemKind](), MenuScene.container),
        (.items, [.file], .file),
        (.items, [.folder], .folder),
        (.items, [.file, .folder], .multiple),
        (.items, [.folder, .folder], .multiple),
        (.toolbar, [], .container),
        (.toolbar, [.file], .file),
        (.toolbar, [.folder], .folder),
        (.toolbar, [.file, .file], .multiple),
        (.container, [], .container),
        (.container, [.file], .container),
        (.sidebar, [], .folder),
        (.sidebar, [.file, .folder], .folder),
    ])
    func mapsFinderSelections(context: MenuContext, kinds: [ItemKind], expected: MenuScene) {
        #expect(MenuScene(selection: MenuSelection(context: context, itemKinds: kinds)) == expected)
    }

    @Test(arguments: [
        (MenuScene.file, "文件"), (.folder, "文件夹"), (.multiple, "多选"), (.container, "空白处"),
    ])
    func previewSelectionsRoundTrip(scene: MenuScene, title: String) {
        #expect(MenuScene(selection: scene.selection) == scene)
        #expect(scene.title == title)
    }
}
