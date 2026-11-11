import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct ConfigTests {
    @Test func emptyFileUsesDefaults() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data("{}".utf8))
        #expect(config == RightHandConfig())
        #expect(config.quickMenu.enabled)
        #expect(config.quickMenu.hotKey == .quickMenuDefault)
    }

    @Test func missingFieldsUseDefaults() throws {
        let json = #"{"quickMenu":{"enabled":false}}"#
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
        #expect(!config.quickMenu.enabled)
        #expect(config.quickMenu.hotKey == .quickMenuDefault)
    }

    @Test func saveThenLoad() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "config.json")

        var config = RightHandConfig()
        config.quickMenu.hotKey = HotKey(keyCode: 0x31, modifiers: [.control, .command], keyLabel: "Space")
        try ConfigStore.save(config, to: url)

        #expect(ConfigStore.load(from: url) == config)
    }

    @Test func unreadableFileFallsBackToDefaults() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "config.json")
        try Data("不是 JSON".utf8).write(to: url)

        #expect(ConfigStore.load(from: url) == RightHandConfig())
        #expect(ConfigStore.load(from: directory.appending(path: "missing.json")) == RightHandConfig())
    }
}

@Suite(.language(.simplifiedChinese))
struct MenuConfigTests {
    @Test func legacyQuickMenuConfigUsesNewDefaults() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(#"{"quickMenu":{"enabled":false}}"#.utf8))
        #expect(!config.quickMenu.enabled)
        #expect(config.menu == .default)
        #expect(config.copyPath.defaultFormat == .fullPath)
    }

    @Test func missingNestedFieldsUseDefaults() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(#"{"menu":{},"copyPath":{}}"#.utf8))
        #expect(config == RightHandConfig())
    }

    @Test func unknownFormatUsesFullPath() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(#"{"copyPath":{"defaultFormat":"future"}}"#.utf8))
        #expect(config.copyPath.defaultFormat == .fullPath)
    }

    @Test func skipsUnknownAndMalformedItemsIndividually() throws {
        let json = #"{"menu":{"items":[{"action":"future"},{"action":"open.editor","enabled":false},{"group":"future"},42,{}, {"separator":true},{"group":"more"},{"action":"copy.path.name"}]}}"#
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
        #expect(config.menu.items == [
            MenuItemConfig(kind: .action(.openInEditor), enabled: false),
            MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .action(.transfer(.move))),
            MenuItemConfig(kind: .action(.transfer(.copy))),
            MenuItemConfig(kind: .group(.more)),
            MenuItemConfig(kind: .action(.copyPathAs(.name))),
        ])
    }

    @Test func newConfigRoundTrip() throws {
        let config = RightHandConfig(copyPath: CopyPathSettings(defaultFormat: .shellEscaped), menu: MenuConfig(items: [
            MenuItemConfig(kind: .group(.new)), MenuItemConfig(kind: .separator),
            MenuItemConfig(kind: .action(.copyPathAs(.fileURL)), enabled: false),
        ]))
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(RightHandConfig.self, from: data) == config)
    }

    @Test func emptyMenuRemainsEmpty() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(#"{"menu":{"items":[]}}"#.utf8))
        #expect(config.menu.items.isEmpty)
    }

    @Test func secondRoundMenuMigratesToDefaults() throws {
        let json = #"{"items":[{"action":"copy.path"},{"group":"copyPathAs"},{"action":"open.terminal"},{"action":"open.editor"},{"group":"new"},{"group":"more"}]}"#
        let menu = try JSONDecoder().decode(MenuConfig.self, from: Data(json.utf8))
        #expect(menu.addingFileTransfers() == .default)
    }

    @Test func disabledLegacyGroupMigratesToDisabledChildren() throws {
        let menu = try JSONDecoder().decode(MenuConfig.self, from: Data(#"{"items":[{"group":"new","enabled":false}]}"#.utf8))
        let group = try #require(menu.items.first)
        #expect(group.children.map(\.kind) == MenuGroup.new.actions.map(MenuItemConfig.Kind.action))
        #expect(group.children.allSatisfy { !$0.enabled })
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(menu)) as? [String: Any])
        let items = try #require(object["items"] as? [[String: Any]])
        #expect(items[0]["enabled"] == nil)
        #expect((items[0]["items"] as? [[String: Any]])?.count == 3)
    }

    @Test func explicitEmptyGroupsRemainEmpty() throws {
        let json = #"{"items":[{"group":"copyPathAs","items":[]},{"customGroup":"custom","items":[]}]}"#
        let menu = try JSONDecoder().decode(MenuConfig.self, from: Data(json.utf8))
        #expect(menu.items.count == 2)
        #expect(menu.items.allSatisfy { $0.children.isEmpty })
        #expect(try JSONDecoder().decode(MenuConfig.self, from: JSONEncoder().encode(menu)) == menu)
    }

    @Test func nestedConfigurationAndScenesRoundTripAsObject() throws {
        let json = #"{"items":[{"group":"copyPathAs","title":"复制为","symbol":"","items":[{"action":"copy.path.name","enabled":false,"title":"取名字","symbol":"tag"},{"separator":true}]},{"customGroup":"custom","title":"常用","symbol":"star","items":[{"action":"open.editor"}]}],"scenes":{"file":[{"action":"copy.path","title":"文件路径"}],"multiple":[],"future":[{"action":"open.terminal"}]}}"#
        let menu = try JSONDecoder().decode(MenuConfig.self, from: Data(json.utf8))
        #expect(menu.items[0].title == "复制为")
        #expect(menu.items[0].symbol == "")
        #expect(menu.items[0].children == [
            MenuItemConfig(kind: .action(.copyPathAs(.name)), enabled: false, title: "取名字", symbol: "tag"),
            MenuItemConfig(kind: .separator),
        ])
        #expect(menu.items[1].kind == .customGroup(id: "custom"))
        #expect(menu.items[1].title == "常用")
        #expect(menu.items[1].symbol == "star")
        #expect(menu.scenes.count == 2)
        #expect(menu.items(for: .file) == [MenuItemConfig(kind: .action(.copyPath), title: "文件路径")])
        #expect(menu.items(for: .multiple).isEmpty)
        #expect(menu.items(for: .folder) == menu.items)
        let data = try JSONEncoder().encode(menu)
        #expect(try JSONDecoder().decode(MenuConfig.self, from: data) == menu)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let scenes = try #require(object["scenes"] as? [String: Any])
        #expect(Set(scenes.keys) == Set(["file", "multiple"]))
        let items = try #require(object["items"] as? [[String: Any]])
        let customChildren = try #require(items[1]["items"] as? [[String: Any]])
        #expect(customChildren[0]["enabled"] == nil)
    }

    @Test func skipsNestedGroupsAndMalformedChildren() throws {
        let json = #"{"items":[{"customGroup":"custom","items":[{"group":"new"},{"customGroup":"nested","items":[{"action":"copy.path"}]},42,{}, {"action":"future"},{"action":"open.editor"},{"separator":true}]},{"group":"more","items":[{"group":"copyPathAs"},{"action":"debug.selftest"}]}]}"#
        let menu = try JSONDecoder().decode(MenuConfig.self, from: Data(json.utf8))
        #expect(menu.items[0].children == [MenuItemConfig(kind: .action(.openInEditor)), MenuItemConfig(kind: .separator)])
        #expect(menu.items[1].children == [MenuItemConfig(kind: .action(.agentSelfTest))])
    }

    @Test func duplicatesKeepFirstDepthFirstOccurrenceInEachMenu() throws {
        let json = #"{"items":[{"action":"copy.path.name","enabled":false},{"group":"copyPathAs","items":[{"action":"copy.path.name"},{"action":"copy.path.fullPath","title":"第一个"}]},{"action":"copy.path.fullPath","title":"第二个"},{"group":"copyPathAs","items":[{"action":"open.editor"}]},{"customGroup":"custom","items":[{"action":"open.terminal"},{"action":"open.terminal"}]}],"scenes":{"file":[{"action":"copy.path.name"},{"action":"copy.path.name"}]}}"#
        let menu = try JSONDecoder().decode(MenuConfig.self, from: Data(json.utf8))
        #expect(menu.items.count == 3)
        #expect(menu.items[0] == MenuItemConfig(kind: .action(.copyPathAs(.name)), enabled: false))
        #expect(menu.items[1].children == [MenuItemConfig(kind: .action(.copyPathAs(.fullPath)), title: "第一个")])
        #expect(menu.items[2].children == [MenuItemConfig(kind: .action(.openInTerminal))])
        #expect(menu.items(for: .file) == [MenuItemConfig(kind: .action(.copyPathAs(.name)))])
    }

    @Test func emptyOrRepeatedCustomGroupIDsBecomeUniqueUUIDs() throws {
        let json = #"{"items":[{"customGroup":"kept"},{"customGroup":""},{"customGroup":"kept"},{"customGroup":""}]}"#
        let menu = try JSONDecoder().decode(MenuConfig.self, from: Data(json.utf8))
        let ids = menu.items.compactMap { item -> String? in
            if case .customGroup(let id) = item.kind { return id }
            return nil
        }
        #expect(ids.count == 4)
        #expect(ids.first == "kept")
        #expect(Set(ids).count == 4)
        #expect(ids.dropFirst().allSatisfy { UUID(uuidString: $0) != nil })
        #expect(try JSONDecoder().decode(MenuConfig.self, from: JSONEncoder().encode(menu)) == menu)
    }

}

@Suite(.language(.simplifiedChinese))
struct ConfigCacheTests {
    @Test func reloadsWhenFileChangesOrDisappears() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "config.json")
        let cache = ConfigCache(url: url)
        #expect(cache.current() == RightHandConfig())
        var config = RightHandConfig()
        config.copyPath.defaultFormat = .name
        try ConfigStore.save(config, to: url)
        #expect(cache.current() == config)
        config.copyPath.defaultFormat = .tildePath
        try ConfigStore.save(config, to: url)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: url.path)
        #expect(cache.current() == config)
        try Data("不是 JSON".utf8).write(to: url)
        #expect(cache.current() == RightHandConfig())
        try FileManager.default.removeItem(at: url)
        #expect(cache.current() == RightHandConfig())
    }

    @Test func unchangedTimestampKeepsCacheUntilForcedReload() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "config.json")
        let date = Date(timeIntervalSince1970: 2000)
        try ConfigStore.save(RightHandConfig(), to: url)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        let cache = ConfigCache(url: url)
        #expect(cache.current() == RightHandConfig())
        let changed = RightHandConfig(copyPath: CopyPathSettings(defaultFormat: .name))
        try ConfigStore.save(changed, to: url)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        #expect(cache.current() == RightHandConfig())
        #expect(cache.reload() == changed)
    }
}

@Suite(.language(.simplifiedChinese))
struct AddableMenuKindsTests {
    private func kinds(in menu: MenuConfig) -> [MenuItemConfig.Kind] {
        MenuEditing.addCandidates(in: menu.items, using: RightHandConfig(menu: menu)).flatMap(\.candidates).map(\.kind)
    }

    @Test func emptyMenuOffersGroupsThenAllActions() {
        #expect(kinds(in: MenuConfig(items: [])) == MenuGroup.allCases.map(MenuItemConfig.Kind.group)
            + MenuAction.all.map(MenuItemConfig.Kind.action))
    }

    @Test func excludesExistingAndDisabledTopLevelItems() {
        let config = MenuConfig(items: [
            MenuItemConfig(kind: .group(.copyPathAs), enabled: false),
            MenuItemConfig(kind: .action(.openInEditor), enabled: false),
            MenuItemConfig(kind: .separator), MenuItemConfig(kind: .separator),
        ])
        #expect(!kinds(in: config).contains(.group(.copyPathAs)))
        #expect(!kinds(in: config).contains(.action(.openInEditor)))
        #expect(!kinds(in: config).contains(.separator))
        #expect(!kinds(in: config).contains(.action(.copyPathAs(.name))))
    }

    @Test func defaultMenuAlreadyContainsEveryAction() {
        #expect(kinds(in: .default).isEmpty)
    }

    @Test func fullMenuHasNoCandidates() {
        let kinds = kinds(in: MenuConfig(items: []))
        #expect(self.kinds(in: MenuConfig(items: kinds.map { MenuItemConfig(kind: $0) })).isEmpty)
    }
}

@Suite(.language(.simplifiedChinese))
struct SettingsWindowTests {
    @Test func legacyAndPartialConfigDefaultToMenu() throws {
        for json in ["{}", #"{"settingsWindow":{}}"#] {
            let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
            #expect(config.settingsWindow.lastPage == "menu")
        }
    }

    @Test func pageSurvivesSaveLoadAndOtherFieldUpdate() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "config.json")
        var config = RightHandConfig(settingsWindow: SettingsWindowSettings(lastPage: "openWith"))
        config.openWith.editor = AppChoice(bundleID: "abnerworks.Typora", name: "Typora")
        try ConfigStore.save(config, to: url)
        var loaded = ConfigStore.load(from: url)
        #expect(loaded == config)
        loaded.copyPath.defaultFormat = .name
        try ConfigStore.save(loaded, to: url)
        let reloaded = ConfigStore.load(from: url)
        #expect(reloaded.settingsWindow.lastPage == "openWith")
        #expect(reloaded.openWith == config.openWith)
        #expect(reloaded.menu == config.menu)
    }
}

@Suite(.language(.simplifiedChinese))
struct MenuBarIconTests {
    @Test func legacyConfigShowsMenuBarIcon() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data("{}".utf8))
        #expect(config.showsMenuBarIcon)
    }

    @Test func hiddenIconSurvivesSaveLoadAndIsRestoredByReset() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "config.json")
        var config = RightHandConfig()
        config.showsMenuBarIcon = false
        try ConfigStore.save(config, to: url)
        let loaded = ConfigStore.load(from: url)
        #expect(!loaded.showsMenuBarIcon)
        #expect(ConfigEditing.resettingSettings(in: loaded).showsMenuBarIcon)
    }
}

@Suite(.language(.simplifiedChinese))
struct LanguageSettingTests {
    @Test func legacyConfigFollowsSystem() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data("{}".utf8))
        #expect(config.language == .system)
    }

    @Test func unknownLanguageFollowsSystemWithoutLosingOtherSettings() throws {
        let json = #"{"language":"fr","showsMenuBarIcon":false}"#
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
        #expect(config.language == .system)
        #expect(!config.showsMenuBarIcon)
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .english])
    func pinnedLanguageSurvivesSaveLoadAndIsRestoredByReset(language: AppLanguage) throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "config.json")
        var config = RightHandConfig()
        config.language = language
        try ConfigStore.save(config, to: url)
        #expect(try String(contentsOf: url, encoding: .utf8).contains(#""language" : "\#(language.rawValue)""#))
        let loaded = ConfigStore.load(from: url)
        #expect(loaded.language == language)
        #expect(ConfigEditing.resettingSettings(in: loaded).language == .system)
    }
}

/// 进程级的语言只有这一组测试会改；串行执行，结束时放回跟随系统。
@Suite(.serialized, .language(.simplifiedChinese))
struct ConfigCacheLanguageTests {
    @Test func cacheAppliesTheLanguageItReads() throws {
        defer { Localization.language = .system }
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "config.json")
        try ConfigStore.save(RightHandConfig(language: .english), to: url)
        let cache = ConfigCache(url: url)
        #expect(cache.current().language == .english)
        #expect(Localization.language == .english)
        try ConfigStore.save(RightHandConfig(language: .simplifiedChinese), to: url)
        #expect(cache.reload().language == .simplifiedChinese)
        #expect(Localization.language == .simplifiedChinese)
        try FileManager.default.removeItem(at: url)
        #expect(cache.reload().language == .system)
        #expect(Localization.language == .system)
    }

    @Test func processLanguageDrivesLookupsOutsideAnyTaskOverride() {
        defer { Localization.language = .system }
        Localization.$taskLanguage.withValue(nil) {
            Localization.language = .english
            #expect(MenuAction.copyPath.title == "Copy Path")
            Localization.language = .simplifiedChinese
            #expect(MenuAction.copyPath.title == "复制路径")
        }
    }
}
