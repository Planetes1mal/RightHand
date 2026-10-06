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
