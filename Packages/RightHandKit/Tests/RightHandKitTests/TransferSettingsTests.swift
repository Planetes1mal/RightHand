import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct TransferSettingsTests {
    @Test func oldConfigDefaultsToEmptyFavorites() throws {
        let config = try JSONDecoder().decode(RightHandConfig.self, from: Data(#"{"openWith":{"editor":{"bundleID":"editor.example","name":"My Editor"}}}"#.utf8))
        #expect(config.transfer.favorites.isEmpty)
        #expect(config.openWith.editor.bundleID == "editor.example")
    }

    @Test func favoritesRoundTripAndNormalizeWithoutRequiringAnExistingDirectory() throws {
        let config = RightHandConfig(transfer: TransferSettings(favorites: [
            "/Volumes/Offline/Projects", "/Users/example/Documents/../Documents", "/Users/example/Documents/",
            "relative/folder", "", "/invalid\0path",
        ]))
        #expect(config.transfer.favorites == ["/Volumes/Offline/Projects", "/Users/example/Documents"])
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(RightHandConfig.self, from: data) == config)
    }

    @Test func decodedFavoritesAreNormalized() throws {
        let settings = try JSONDecoder().decode(TransferSettings.self, from: Data(#"{"favorites":["/a/b/../c","/a/c/","relative"]}"#.utf8))
        #expect(settings.favorites == ["/a/c"])
        #expect(try JSONDecoder().decode(TransferSettings.self, from: Data("{}".utf8)).favorites.isEmpty)
    }

    @Test func favoriteMovesToRequestedPositionAndStaysInRange() {
        var settings = TransferSettings(favorites: ["/a", "/b", "/c"])
        settings.moveFavorite("/c", to: 0)
        #expect(settings.favorites == ["/c", "/a", "/b"])
        settings.moveFavorite("/c", to: 1)
        #expect(settings.favorites == ["/a", "/c", "/b"])
        settings.moveFavorite("/a", to: 9)
        #expect(settings.favorites == ["/c", "/b", "/a"])
        settings.moveFavorite("/b", to: -3)
        #expect(settings.favorites == ["/b", "/c", "/a"])
        settings.moveFavorite("/missing", to: 0)
        #expect(settings.favorites == ["/b", "/c", "/a"])
    }

    @Test func recentDestinationMovesToFrontWithoutDuplicates() {
        var history = TransferHistory(destinations: ["/first", "/second", "/third"])
        history.record("/second/")
        #expect(history.destinations == ["/second", "/first", "/third"])
        history.record("relative")
        #expect(history.destinations == ["/second", "/first", "/third"])
    }

    @Test func recentsKeepOnlyNewestEightValidUniqueDestinations() throws {
        var history = TransferHistory()
        for number in 0..<12 { history.record("/destination/\(number)") }
        #expect(history.destinations == (4..<12).reversed().map { "/destination/\($0)" })
        let json = #"{"destinations":["relative","/one","/one/","/two"]}"#
        let decoded = try JSONDecoder().decode(TransferHistory.self, from: Data(json.utf8))
        #expect(decoded.destinations == ["/one", "/two"])
        #expect(try JSONDecoder().decode(TransferHistory.self, from: JSONEncoder().encode(history)) == history)
    }

    @Test func historyPersistsSeparatelyAndDoesNotChangeSettings() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let configURL = directory.appending(path: "config.json")
        let historyURL = directory.appending(path: "transfer-history.json")
        let config = RightHandConfig(transfer: TransferSettings(favorites: ["/favorite"]))
        try ConfigStore.save(config, to: configURL)
        let original = try Data(contentsOf: configURL)

        #expect(TransferHistoryStore.load(from: historyURL).destinations.isEmpty)
        try TransferHistoryStore.record("/one", to: historyURL)
        try TransferHistoryStore.record("/two", to: historyURL)
        try TransferHistoryStore.record("/one", to: historyURL)
        #expect(TransferHistoryStore.load(from: historyURL).destinations == ["/one", "/two"])
        #expect(try Data(contentsOf: configURL) == original)

        var changed = ConfigStore.load(from: configURL)
        changed.transfer.favorites.append("/two")
        try ConfigStore.save(changed, to: configURL)
        #expect(TransferHistoryStore.load(from: historyURL).destinations == ["/one", "/two"])

        try TransferHistoryStore.clear(at: historyURL)
        #expect(TransferHistoryStore.load(from: historyURL).destinations.isEmpty)
        #expect(ConfigStore.load(from: configURL).transfer.favorites == ["/favorite", "/two"])
        try TransferHistoryStore.clear(at: historyURL)
    }

    @Test func invalidHistoryReadIsEmptyAndUnwritableHistoryThrows() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "history.json")
        try Data("invalid".utf8).write(to: url)
        #expect(TransferHistoryStore.load(from: url).destinations.isEmpty)
        #expect(throws: (any Error).self) {
            try TransferHistoryStore.record("/one", to: url.appending(path: "not-a-directory.json"))
        }
    }
}
