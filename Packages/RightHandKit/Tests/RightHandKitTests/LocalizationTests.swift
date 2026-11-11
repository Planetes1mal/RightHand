import Foundation
import Testing
@testable import RightHandKit

/// 把语言固定在测试自己的任务里。这台机器的首选语言不一定是中文，
/// 而大部分测试断言的是中文标题，所以每个测试套件都挂上 `.language(.simplifiedChinese)`。
struct LanguageTrait: SuiteTrait, TestTrait, TestScoping {
    let language: AppLanguage
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test, testCase: Test.Case?,
        performing function: @Sendable () async throws -> Void
    ) async throws {
        try await Localization.$taskLanguage.withValue(language) { try await function() }
    }
}

extension Trait where Self == LanguageTrait {
    static func language(_ language: AppLanguage) -> Self { Self(language: language) }
}

@Suite(.language(.simplifiedChinese))
struct LocalizationTests {
    @Test func pinnedChineseReturnsTheSourceText() {
        #expect(MenuAction.copyPath.title == "复制路径")
        #expect(MenuGroup.copyPathAs.title == "复制路径为")
        #expect(MenuScene.container.title == "空白处")
        #expect(TransferOperation.move.title == "移动到…")
        #expect(NamingError.empty.localizedDescription == "名称不能为空")
    }

    @Test(.language(.english)) func pinnedEnglishReturnsTheTranslation() {
        #expect(MenuAction.copyPath.title == "Copy Path")
        #expect(MenuAction.copyPathAs(.fullPath).fullTitle(using: RightHandConfig()) == "Copy Full Path")
        #expect(MenuGroup.copyPathAs.title == "Copy Path As")
        #expect(MenuScene.allCases.map(\.title) == ["File", "Folder", "Multiple Items", "Empty Space"])
        #expect(TransferOperation.allCases.map(\.title) == ["Move to…", "Copy to…"])
        #expect(PathFormat.relativePath.title == "Relative Path")
        #expect(NamingError.empty.localizedDescription == "The name can’t be empty")
    }

    @Test func formatKeysAreFilledInBothLanguages() {
        var config = RightHandConfig()
        config.openWith.terminal = AppChoice(bundleID: "com.mitchellh.ghostty", name: "Ghostty")
        let error = CopyFormattingError.notInFolder(name: "a.txt", folderName: "docs")
        #expect(MenuAction.openInTerminal.title(using: config) == "在 Ghostty 中打开")
        #expect(error.localizedDescription == "没有复制：「a.txt」不在「docs」文件夹里。")
        Localization.$taskLanguage.withValue(.english) {
            #expect(MenuAction.openInTerminal.title(using: config) == "Open in Ghostty")
            #expect(error.localizedDescription == "Nothing copied: “a.txt” isn’t in the “docs” folder.")
        }
    }

    @Test(.language(.english)) func pluralFollowsTheNumberInEnglish() throws {
        let items = [MenuItemConfig(kind: .group(.copyPathAs), children: [MenuItemConfig(kind: .action(.copyPathAs(.name)))])]
        let one = try #require(MenuEditing.itemInfo(at: MenuPosition(topLevel: 0), in: items, using: RightHandConfig()))
        #expect(one.detail == "Built-in group, 1 item")
        let all = try #require(MenuEditing.itemInfo(at: MenuPosition(topLevel: 1), in: MenuConfig.default.items, using: RightHandConfig()))
        #expect(all.detail == "Built-in group, \(PathFormat.allCases.count) items")
    }

    @Test func builtInTerminalNameFollowsLanguageAndPickedNamesAreData() {
        let picked = AppChoice(bundleID: "com.apple.Terminal", name: "我的终端")
        #expect(OpenWithSettings.defaultTerminal.displayName == "终端")
        #expect(picked.displayName == "我的终端")
        Localization.$taskLanguage.withValue(.english) {
            #expect(OpenWithSettings.defaultTerminal.displayName == "Terminal")
            #expect(picked.displayName == "我的终端")
            #expect(MenuAction.openInTerminal.title(using: RightHandConfig()) == "Open in Terminal")
        }
    }

    @Test func unknownKeyFallsBackToTheSourceText() {
        for language in AppLanguage.allCases {
            Localization.$taskLanguage.withValue(language) {
                #expect(Localization.string("没有译文的键 \(3)", bundle: .kit) == "没有译文的键 3")
            }
        }
    }

    @Test func kitBundleHasBothLanguages() {
        #expect(Bundle.kit != Bundle.main)
        #expect(Set(Bundle.kit.localizations).isSuperset(of: ["zh-Hans", "en"]))
    }

    @Test func localeIsOnlySetForPinnedLanguages() {
        #expect(AppLanguage.system.locale == nil)
        #expect(AppLanguage.simplifiedChinese.locale?.identifier == "zh-Hans")
        #expect(AppLanguage.english.locale?.identifier == "en")
    }
}
