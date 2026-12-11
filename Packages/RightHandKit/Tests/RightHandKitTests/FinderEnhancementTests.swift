import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct FinderEnhancementTests {
    @Test func windowLayoutDoesNotRequireReadingFinderPaths() {
        var settings = FinderEnhancementSettings()
        settings.windowLayoutEnabled = true
        #expect(!settings.needsFolderPath)
        for feature in [\FinderEnhancementSettings.viewEnabled, \.quickGoEnabled, \.reopenEnabled] {
            var enabled = settings
            enabled[keyPath: feature] = true
            #expect(enabled.needsFolderPath)
        }
    }

    @Test func legacyConfigurationKeepsEnhancementsOff() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(#"{"language":"en"}"#.utf8))
        #expect(config.finderEnhancements == FinderEnhancementSettings())
        #expect(config.finderEnhancements.viewRule(for: URL(fileURLWithPath: "/Projects")) == nil)
        #expect(config.language == .english)
        let partial = try JSONDecoder().decode(FinderEnhancementSettings.self, from: Data(#"{"quickGoEnabled":true}"#.utf8))
        #expect(partial.quickGoEnabled && !partial.viewEnabled)
    }

    @Test func nearestMatchingDirectoryWinsWithoutMatchingSimilarNames() {
        var settings = FinderEnhancementSettings()
        settings.viewEnabled = true
        let bySize = FinderViewRule(sort: .size)
        let ungrouped = FinderViewRule(group: .none)
        settings.overrides = [
            .init(path: "/Project", rule: bySize),
            .init(path: "/Project/Images", rule: ungrouped, includesSubfolders: false)
        ]
        func rule(_ path: String) -> FinderViewRule? { settings.viewRule(for: URL(fileURLWithPath: path)) }
        #expect(rule("/Project/Images") == ungrouped)
        #expect(rule("/Project/Images/Raw") == bySize)
        #expect(rule("/Projects") == settings.defaultRule)
        #expect(rule("/Project/Images")?.sort == .keep)
    }

    @Test func legacySharedRuleBecomesIndependentForEachDirectory() throws {
        let old = #"""
        {
          "viewEnabled": true, "cutPasteEnabled": true, "selectedPresetID": "work",
          "presets": [
            {"id":"work","name":"工作","rule":{"view":"list","sort":"size","group":"none"}},
            {"id":"unused","name":"照片","rule":{"view":"gallery","sort":"dateAdded","group":"keep"}}
          ],
          "overrides":[{"path":"/Work","presetID":"work","includesSubfolders":true}]
        }
        """#
        let decoder = JSONDecoder()
        var settings = try decoder.decode(FinderEnhancementSettings.self, from: Data(old.utf8))
        let before = FinderViewRule(view: .list, group: .none, sort: .size)
        #expect(settings.defaultRule == before)
        settings.defaultRule.sort = .kind
        let encoded = try JSONEncoder().encode(settings)
        let saved = try decoder.decode(FinderEnhancementSettings.self, from: encoded)
        #expect(saved.defaultRule == FinderViewRule(view: .list, group: .none, sort: .kind))
        #expect(saved.viewRule(for: URL(fileURLWithPath: "/Work/Child")) == before)
        #expect(saved.cutPasteEnabled)
        let json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect((json["presets"] as? [[String: Any]])?.count == 2)
    }

    @Test func directSettingsSaveWithoutCreatingAPreset() throws {
        var settings = FinderEnhancementSettings()
        settings.viewEnabled = true
        settings.defaultRule = FinderViewRule(view: .keep, group: .keep, sort: .dateModified)
        settings.overrides = [.init(path: "/Images", rule: .init(group: .none))]
        let encoded = try JSONEncoder().encode(settings)
        let json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(json["presets"] == nil && json["selectedPresetID"] == nil)
        #expect(try JSONDecoder().decode(FinderEnhancementSettings.self, from: encoded) == settings)
    }
}
