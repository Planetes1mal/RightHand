import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct CopySettingsTests {
    @Test func missingAndUnknownFieldsUseDefaults() throws {
        for json in ["{}", #"{"defaultFormat":"future","notice":"future","relativePath":{"base":"future","fallback":"future"}}"#] {
            let settings = try JSONDecoder().decode(CopyPathSettings.self, from: Data(json.utf8))
            #expect(settings == CopyPathSettings())
            #expect(settings.defaultFormat == .fullPath)
            #expect(settings.notice == .content)
            #expect(settings.relativePath.base == .gitRoot)
            #expect(settings.relativePath.folder == nil)
            #expect(settings.relativePath.fallback == .fullPath)
        }
    }

    @Test func customDefaultsResolveAndInvalidFormatIDsAreRemoved() throws {
        let json = #"{"defaultFormat":"custom.kept","notice":"short","relativePath":{"base":"folder","folder":"/Projects","fallback":"skip"},"customFormats":[{"id":"kept","name":"Markdown 链接","template":"[{name}]({path})"},{"id":"","name":"空 ID","template":"{name}"},{"id":"kept","name":"重复","template":"{url}"}]}"#
        let settings = try JSONDecoder().decode(CopyPathSettings.self, from: Data(json.utf8))
        #expect(settings.defaultFormat == .custom("kept"))
        #expect(settings.notice == .short)
        #expect(settings.relativePath == RelativePathSettings(base: .folder, folder: "/Projects", fallback: .skip))
        #expect(settings.customFormats == [CustomCopyFormat(id: "kept", name: "Markdown 链接", template: "[{name}]({path})")])
        #expect(try JSONDecoder().decode(CopyPathSettings.self, from: JSONEncoder().encode(settings)) == settings)
        let missing = try JSONDecoder().decode(CopyPathSettings.self, from: Data(#"{"defaultFormat":"custom.missing"}"#.utf8))
        #expect(missing.defaultFormat == .fullPath)
    }

    @Test(arguments: [CopyFormat.fullPath, .relativePath, .custom("custom-id")])
    func defaultFormatEncodesAsRawString(format: CopyFormat) throws {
        let custom = CustomCopyFormat(id: "custom-id", name: "名称", template: "{name}")
        let settings = CopyPathSettings(defaultFormat: format, notice: .off, customFormats: [custom])
        let data = try JSONEncoder().encode(settings)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["defaultFormat"] as? String == format.rawValue)
        #expect(object["notice"] as? String == "off")
        #expect(try JSONDecoder().decode(CopyPathSettings.self, from: data) == settings)
    }

    @Test func missingCustomReferencesAreRemovedFromCommonAndSceneMenus() throws {
        let json = #"{"copyPath":{"customFormats":[{"id":"kept","name":"名称","template":"{name}"}]},"menu":{"items":[{"action":"copy.custom.missing"},{"group":"copyPathAs","items":[{"action":"copy.custom.kept"},{"action":"copy.custom.missing"}]}],"scenes":{"file":[{"customGroup":"custom","items":[{"action":"copy.custom.missing"},{"action":"copy.custom.kept"}]}],"multiple":[{"action":"copy.custom.missing"}]}}}"#
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
        #expect(config.menu.items.count == 3)
        #expect(config.menu.items[0].children == [MenuItemConfig(kind: .action(.copyCustom("kept")))])
        #expect(config.menu.items(for: .file)[0].children == [MenuItemConfig(kind: .action(.copyCustom("kept")))])
        #expect(config.menu.items(for: .multiple).isEmpty)
    }
}

@Suite(.language(.simplifiedChinese))
struct CustomCopyMenuTests {
    @Test(arguments: [
        ("中文链接", "中文链接", "复制中文链接"),
        ("Markdown 链接", "Markdown 链接", "复制 Markdown 链接"),
        ("123", "123", "复制 123"),
        ("#链接", "#链接", "复制 #链接"),
        ("", "未命名格式", "复制未命名格式"),
    ])
    func titlesRespectCustomNameAndLocation(name: String, short: String, full: String) {
        let action = MenuAction.copyCustom("format")
        let item = MenuItemConfig(kind: .action(action))
        var config = RightHandConfig(copyPath: CopyPathSettings(customFormats: [CustomCopyFormat(id: "format", name: name, template: "{path}")]))
        #expect(MenuAction(id: action.id) == action)
        #expect(action.id == "copy.custom.format")
        #expect(!MenuAction.all.contains(action))
        #expect(action.title(using: config) == short)
        #expect(action.fullTitle(using: config) == full)
        #expect(action.symbol.isEmpty)
        config.menu = MenuConfig(items: [item])
        #expect(MenuLayout.entries(for: MenuScene.file.selection, config: config) == [.action(action, title: full, symbol: "")])
        config.menu = MenuConfig(items: [MenuItemConfig(kind: .group(.copyPathAs), children: [item])])
        #expect(MenuLayout.entries(for: MenuScene.file.selection, config: config) == [
            .submenu(id: "copyPathAs", title: "复制路径为", symbol: "doc.on.doc", entries: [.action(action, title: short, symbol: "")]),
        ])
    }

    @Test func emptyTemplatesStayConfiguredButDisappearFromMenus() {
        let empty = CustomCopyFormat(id: "empty", name: "空格式", template: "")
        let config = RightHandConfig(
            copyPath: CopyPathSettings(defaultFormat: .custom("empty"), customFormats: [empty]),
            menu: MenuConfig(items: [MenuItemConfig(kind: .group(.copyPathAs), children: [
                MenuItemConfig(kind: .action(.copyCustom("empty"))),
            ])])
        )
        #expect(config.copyPath.defaultFormat == .custom("empty"))
        #expect(config.menu.items[0].children.count == 1)
        #expect(MenuLayout.entries(for: MenuScene.file.selection, config: config).isEmpty)
    }
}
