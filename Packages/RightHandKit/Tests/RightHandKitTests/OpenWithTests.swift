import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct OpenWithTests {
    private let typora = AppChoice(bundleID: "abnerworks.Typora", name: "Typora")
    private let iterm = AppChoice(bundleID: "com.googlecode.iterm2", name: "iTerm2")

    private func decode(_ json: String) throws -> RightHandConfig {
        try JSONDecoder().decode(RightHandConfig.self, from: Data(json.utf8))
    }

    @Test func defaultsAndLegacyConfig() throws {
        for json in ["{}", #"{"openWith":{}}"#, #"{"quickMenu":{"enabled":false}}"#] {
            let config = try decode(json)
            #expect(config.openWith.terminal == AppChoice(bundleID: "com.apple.Terminal", name: "终端"))
            #expect(config.openWith.editor == AppChoice(bundleID: "com.microsoft.VSCode", name: "VS Code"))
        }
    }

    @Test func missingTerminalUsesDefault() throws {
        let config = try decode(#"{"openWith":{"editor":{"bundleID":"abnerworks.Typora","name":"Typora"}}}"#)
        #expect(config.openWith.editor == typora)
        #expect(config.openWith.terminal == OpenWithSettings.defaultTerminal)
    }

    @Test func missingEditorUsesDefault() throws {
        let config = try decode(#"{"openWith":{"terminal":{"bundleID":"com.googlecode.iterm2","name":"iTerm2"}}}"#)
        #expect(config.openWith.terminal == iterm)
        #expect(config.openWith.editor == OpenWithSettings.defaultEditor)
    }

    @Test func emptyChoiceFallsBackIndividually() throws {
        for invalid in [AppChoice(bundleID: "", name: "名称"), AppChoice(bundleID: "test.app", name: "")] {
            for settings in [OpenWithSettings(terminal: invalid, editor: typora), OpenWithSettings(terminal: iterm, editor: invalid)] {
                let data = try JSONEncoder().encode(RightHandConfig(openWith: settings))
                let config = try JSONDecoder().decode(RightHandConfig.self, from: data)
                #expect(config.openWith.terminal == (settings.terminal == invalid ? OpenWithSettings.defaultTerminal : iterm))
                #expect(config.openWith.editor == (settings.editor == invalid ? OpenWithSettings.defaultEditor : typora))
            }
        }
    }

    @Test func roundTripPreservesOtherSettings() throws {
        let config = RightHandConfig(copyPath: CopyPathSettings(defaultFormat: .name),
                                    openWith: OpenWithSettings(terminal: iterm, editor: typora))
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(RightHandConfig.self, from: data) == config)
    }

    @Test func configuredTitles() {
        var config = RightHandConfig()
        config.openWith.terminal.name = "Terminal"
        #expect(MenuAction.openInTerminal.title(using: config) == "在终端打开")
        #expect(MenuAction.openInEditor.title(using: config) == "用 VS Code 打开")
        config.openWith = OpenWithSettings(terminal: iterm, editor: typora)
        #expect(MenuAction.openInTerminal.title(using: config) == "在 iTerm2 中打开")
        #expect(MenuAction.openInEditor.title(using: config) == "用 Typora 打开")
        #expect(MenuAction.openInEditor.title == "用编辑器打开")
        for action in MenuAction.all where action != .openInTerminal && action != .openInEditor {
            #expect(action.title(using: config) == action.title)
        }
    }

    @Test func catalogHasUniqueIDsAndNames() {
        let choices = AppCatalog.terminals + AppCatalog.editors
        #expect(Set(choices.map(\.bundleID)).count == choices.count)
        #expect(choices.allSatisfy { !$0.name.isEmpty && !$0.bundleID.isEmpty })
        #expect(AppCatalog.terminals.contains(OpenWithSettings.defaultTerminal))
        #expect(AppCatalog.editors.contains(OpenWithSettings.defaultEditor))
    }
}
