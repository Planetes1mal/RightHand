import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct ShortcutConfigTests {
    private let copyKey = HotKey(keyCode: 8, modifiers: [.control, .option], keyLabel: "C")

    @Test func missingShortcutsDefaultToEmpty() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data("{}".utf8))
        #expect(config.shortcuts.isEmpty)
    }

    @Test func decodingKeepsOnlyValidUniqueCopyFormatsInOrder() throws {
        let json = #"{"copyPath":{"customFormats":[{"id":"custom","name":"自定义","template":"{name}"}]},"quickMenu":{"enabled":false},"shortcuts":[{"action":"open.editor","hotKey":{"keyCode":8,"modifiers":786432,"keyLabel":"C"}},{"action":"copy.path","hotKey":{"keyCode":8,"modifiers":786432,"keyLabel":"C"}},{"action":"future","hotKey":{"keyCode":8,"modifiers":786432,"keyLabel":"C"}},{"action":"copy.path.name","hotKey":{"keyCode":8,"modifiers":0,"keyLabel":"C"}},{"action":"copy.path.tildePath","enabled":false,"hotKey":{"keyCode":8,"modifiers":786432,"keyLabel":"C"}},{"action":"copy.path.tildePath","hotKey":{"keyCode":9,"modifiers":786432,"keyLabel":"V"}},{"action":"copy.path.name","hotKey":{"keyCode":8,"modifiers":786432,"keyLabel":"不同标签"}},{"action":"copy.path.fileURL","hotKey":{"keyCode":15,"modifiers":786432,"keyLabel":"不同标签"}},{"action":"copy.custom.missing","hotKey":{"keyCode":9,"modifiers":786432,"keyLabel":"V"}},{"action":"copy.custom.custom","hotKey":{"keyCode":9,"modifiers":786432,"keyLabel":"V"}},{"action":"copy.path.name","hotKey":{"keyCode":46,"modifiers":1048576,"keyLabel":"M"}}]}"#
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
        #expect(config.shortcuts == [
            FormatShortcut(action: .copyPathAs(.tildePath), hotKey: copyKey, enabled: false),
            FormatShortcut(action: .copyCustom("custom"), hotKey: HotKey(keyCode: 9, modifiers: [.control, .option], keyLabel: "V")),
            FormatShortcut(action: .copyPathAs(.name), hotKey: HotKey(keyCode: 46, modifiers: [.command], keyLabel: "M")),
        ])
    }

    @Test func initializerAlsoNormalizesConflicts() {
        let duplicateLabel = HotKey(keyCode: 8, modifiers: [.control, .option], keyLabel: "c")
        let config = RightHandConfig(shortcuts: [
            FormatShortcut(action: .copyPathAs(.name), hotKey: copyKey),
            FormatShortcut(action: .copyPathAs(.fullPath), hotKey: duplicateLabel),
            FormatShortcut(action: .copyPathAs(.fileURL), hotKey: .quickMenuDefault),
            FormatShortcut(action: .copyCustom("missing"), hotKey: HotKey(keyCode: 9, modifiers: [.control], keyLabel: "V")),
        ])
        #expect(config.shortcuts == [FormatShortcut(action: .copyPathAs(.name), hotKey: copyKey)])
    }

    @Test func shortcutsRoundTripAndOnlyDisabledWritesEnabled() throws {
        let config = RightHandConfig(shortcuts: [
            FormatShortcut(action: .copyPathAs(.relativePath), hotKey: copyKey),
            FormatShortcut(action: .copyPathAs(.name), hotKey: HotKey(keyCode: 9, modifiers: [.option], keyLabel: "V"), enabled: false),
        ])
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(RightHandConfig.self, from: data) == config)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let shortcuts = try #require(object["shortcuts"] as? [[String: Any]])
        #expect(shortcuts[0]["action"] as? String == "copy.path.relativePath")
        #expect(shortcuts[0]["enabled"] == nil)
        #expect(shortcuts[1]["enabled"] as? Bool == false)
    }
}

@Suite(.language(.simplifiedChinese))
struct ShortcutValidationTests {
    private let copyKey = HotKey(keyCode: 8, modifiers: [.control, .option], keyLabel: "C")

    @Test(arguments: [HotKey.Modifiers(), [.shift], [.command], [.command, .shift]])
    func recordingRequiresControlOrOption(modifiers: HotKey.Modifiers) {
        let key = HotKey(keyCode: 8, modifiers: modifiers, keyLabel: "C")
        #expect(ShortcutValidation.message(for: key, recording: .copyPathAs(.name), config: RightHandConfig()) == "需要包含 ⌃ 或 ⌥。")
    }

    @Test(arguments: [HotKey.Modifiers.control, .option, [.control, .option], [.command, .option, .shift]])
    func recordingAcceptsControlOrOption(modifiers: HotKey.Modifiers) {
        let key = HotKey(keyCode: 8, modifiers: modifiers, keyLabel: "C")
        #expect(ShortcutValidation.message(for: key, recording: .copyPathAs(.name), config: RightHandConfig()) == nil)
    }

    @Test func quickMenuConflictIncludesDisabledMenu() {
        let config = RightHandConfig(quickMenu: QuickMenuSettings(enabled: false))
        #expect(ShortcutValidation.message(for: .quickMenuDefault, recording: .copyPathAs(.name), config: config)
            == "⌃⌥R 已经用来呼出右手菜单了，请换一个。")
        #expect(ShortcutValidation.message(for: .quickMenuDefault, recording: nil, config: config) == nil)
    }

    @Test func formatConflictIncludesDisabledShortcutAndUsesFullTitle() {
        let config = RightHandConfig(shortcuts: [FormatShortcut(action: .copyPathAs(.tildePath), hotKey: copyKey, enabled: false)])
        #expect(ShortcutValidation.message(for: copyKey, recording: .copyPathAs(.name), config: config)
            == "⌃⌥C 已经给「复制 ~ 开头的路径」用了，请换一个。")
        #expect(ShortcutValidation.message(for: copyKey, recording: nil, config: config)
            == "⌃⌥C 已经给「复制 ~ 开头的路径」用了，请换一个。")
        #expect(ShortcutValidation.message(for: copyKey, recording: .copyPathAs(.tildePath), config: config) == nil)
    }

    @Test func customConflictUsesConfiguredName() {
        let custom = CustomCopyFormat(id: "markdown", name: "Markdown 链接", template: "[{name}]({path})")
        let config = RightHandConfig(
            copyPath: CopyPathSettings(customFormats: [custom]),
            shortcuts: [FormatShortcut(action: .copyCustom("markdown"), hotKey: copyKey)]
        )
        #expect(ShortcutValidation.message(for: copyKey, recording: .copyPathAs(.name), config: config)
            == "⌃⌥C 已经给「复制 Markdown 链接」用了，请换一个。")
        #expect(ShortcutValidation.message(for: copyKey, recording: .copyCustom("markdown"), config: config) == nil)
    }

    @Test func invalidRecordingRuleTakesPrecedenceOverConflicts() {
        let key = HotKey(keyCode: 8, modifiers: [.command], keyLabel: "C")
        let config = RightHandConfig(shortcuts: [FormatShortcut(action: .copyPathAs(.name), hotKey: key)])
        #expect(key.isValid)
        #expect(config.shortcuts.count == 1)
        #expect(ShortcutValidation.message(for: key, recording: nil, config: config) == "需要包含 ⌃ 或 ⌥。")
    }
}
