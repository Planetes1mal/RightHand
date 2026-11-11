import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct ConfigEditingTests {
    private let custom = CustomCopyFormat(id: "existing", name: "链接", template: "{url}")

    @Test func addingFormatAppendsToEachExistingCopyGroupOnly() {
        var config = RightHandConfig()
        config.menu.scenes[.file] = [MenuItemConfig(kind: .group(.copyPathAs), children: [])]
        config.menu.scenes[.folder] = [MenuItemConfig(kind: .action(.copyPath))]
        let updated = ConfigEditing.addingCustomFormat(to: config, id: "new-id")
        #expect(updated.copyPath.customFormats == [.init(id: "new-id", name: "新格式", template: "{path}")])
        #expect(updated.menu.items[1].children.last?.kind == .action(.copyCustom("new-id")))
        #expect(updated.menu.scenes[.file]?.first?.children.map(\.kind) == [.action(.copyCustom("new-id"))])
        #expect(updated.menu.scenes[.folder] == config.menu.scenes[.folder])
        #expect(updated.menu.scenes[.multiple] == nil)
        #expect(config.copyPath.customFormats.isEmpty)
    }

    @Test func deletionCascadesAcrossAllMenusAndShortcutAndDefault() {
        let action = MenuItemConfig(kind: .action(.copyCustom(custom.id)), enabled: false)
        let group = MenuItemConfig(kind: .customGroup(id: "g"), title: "常用", children: [action])
        var config = RightHandConfig(copyPath: .init(defaultFormat: .custom(custom.id), customFormats: [custom]),
                                     menu: MenuConfig(items: [group], scenes: [.file: [action], .folder: [group]]),
                                     shortcuts: [.init(action: .copyCustom(custom.id), hotKey: .init(keyCode: 8, modifiers: [.control], keyLabel: "C"))])
        config.quickMenu.enabled = false
        let updated = ConfigEditing.deletingCustomFormat(custom.id, from: config)
        #expect(updated.copyPath.customFormats.isEmpty)
        #expect(updated.copyPath.defaultFormat == .fullPath)
        #expect(updated.shortcuts.isEmpty)
        #expect(updated.menu.items.first?.children.isEmpty == true)
        #expect(updated.menu.scenes[.file]?.isEmpty == true)
        #expect(updated.menu.scenes[.folder]?.first?.children.isEmpty == true)
        #expect(!updated.quickMenu.enabled)
    }

    @Test func deletionKeepsOtherFormatsAndDefaultAndShortcuts() {
        let config = RightHandConfig(copyPath: .init(defaultFormat: .name, customFormats: [custom]),
                                     shortcuts: [.init(action: .copyPathAs(.name), hotKey: .init(keyCode: 8, modifiers: [.control], keyLabel: "C"))])
        let updated = ConfigEditing.deletingCustomFormat(custom.id, from: config)
        #expect(updated.copyPath.defaultFormat == .name)
        #expect(updated.shortcuts == config.shortcuts)
        #expect(updated.menu == config.menu)
    }

    @Test func separateSceneStartsAsExactCopyAndThenBecomesIndependent() {
        var config = RightHandConfig()
        config.menu.items[1].children[0].enabled = false
        var separate = ConfigEditing.settingSeparateMenu(true, for: .file, in: config)
        #expect(separate.menu.scenes[.file] == config.menu.items)
        #expect(!ConfigEditing.needsDiscardConfirmation(for: .file, in: separate))
        separate.menu.scenes[.file]?.removeFirst()
        #expect(ConfigEditing.needsDiscardConfirmation(for: .file, in: separate))
        #expect(separate.menu.items == config.menu.items)
        #expect(ConfigEditing.settingSeparateMenu(true, for: .file, in: separate) == separate)
        #expect(ConfigEditing.settingSeparateMenu(false, for: .file, in: separate) == config)
    }

    @Test func resettingOneMenuIncludesCustomFormatsAndPreservesOtherMenus() {
        var config = RightHandConfig(copyPath: .init(customFormats: [custom]), menu: MenuConfig(items: [], scenes: [.file: []]))
        config.menu.items = [MenuItemConfig(kind: .action(.copyPath), title: "自定")]
        let reset = ConfigEditing.resettingMenu(for: .file, in: config)
        #expect(reset.menu.items == config.menu.items)
        #expect(reset.menu.scenes[.file]?.count == 8)
        #expect(reset.menu.scenes[.file]?[1].children.map(\.kind) == PathFormat.allCases.map { .action(.copyPathAs($0)) } + [.action(.copyCustom(custom.id))])
        let common = ConfigEditing.resettingMenu(for: nil, in: reset)
        #expect(common.menu.items == reset.menu.scenes[.file])
        #expect(common.menu.scenes == reset.menu.scenes)
    }

    @Test func resettingAllSettingsPreservesOnlyWindow() {
        let config = RightHandConfig(copyPath: .init(defaultFormat: .name, notice: .off, customFormats: [custom]),
                                     menu: MenuConfig(items: []), quickMenu: .init(enabled: false),
                                     settingsWindow: .init(lastPage: "advanced"))
        #expect(ConfigEditing.resettingSettings(in: config) == RightHandConfig(settingsWindow: config.settingsWindow))
    }
}
