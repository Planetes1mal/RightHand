import Foundation
import Testing
@testable import RightHandKit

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
}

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

struct AddableMenuKindsTests {
    @Test func emptyMenuOffersGroupsThenAllActions() {
        #expect(MenuConfig(items: []).addableKinds == MenuGroup.allCases.map(MenuItemConfig.Kind.group)
            + MenuAction.all.map(MenuItemConfig.Kind.action))
    }

    @Test func excludesExistingAndDisabledTopLevelItems() {
        let config = MenuConfig(items: [
            MenuItemConfig(kind: .group(.copyPathAs), enabled: false),
            MenuItemConfig(kind: .action(.openInEditor), enabled: false),
            MenuItemConfig(kind: .separator), MenuItemConfig(kind: .separator),
        ])
        #expect(!config.addableKinds.contains(.group(.copyPathAs)))
        #expect(!config.addableKinds.contains(.action(.openInEditor)))
        #expect(!config.addableKinds.contains(.separator))
        #expect(config.addableKinds.contains(.action(.copyPathAs(.name))))
    }

    @Test func defaultMenuOffersGroupChildrenIndividually() {
        #expect(MenuConfig.default.addableKinds == MenuAction.all.filter {
            $0 != .copyPath && $0 != .openInTerminal && $0 != .openInEditor
        }.map(MenuItemConfig.Kind.action))
    }

    @Test func fullMenuHasNoCandidates() {
        let kinds = MenuConfig(items: []).addableKinds
        #expect(MenuConfig(items: kinds.map { MenuItemConfig(kind: $0) }).addableKinds.isEmpty)
    }
}

struct SettingsWindowTests {
    @Test func legacyAndPartialConfigDefaultToOverview() throws {
        for json in ["{}", #"{"settingsWindow":{}}"#] {
            let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
            #expect(config.settingsWindow.lastPage == "overview")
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
