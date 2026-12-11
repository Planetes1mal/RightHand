import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct FileTransferTests {
    @Test(arguments: TransferOperation.allCases)
    func transfersFilesAndFolders(operation: TransferOperation) async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let file = try fixture.file("source/笔记.md", text: "contents")
        let folder = try fixture.folder("source/资料")
        _ = try fixture.file("source/资料/内部.txt", text: "nested")
        let destination = try fixture.folder("destination")

        let result = await FileTransferEngine.run(sources: [file, folder], to: destination, operation: operation) { _ in .skip }

        #expect(result.completed.count == 2)
        #expect(result.failures.isEmpty)
        #expect(result.skipped.isEmpty)
        #expect(try fixture.read("destination/笔记.md") == "contents")
        #expect(try fixture.read("destination/资料/内部.txt") == "nested")
        #expect(fixture.exists("source/笔记.md") == (operation == .copy))
        #expect(fixture.exists("source/资料") == (operation == .copy))
        #expect(try fixture.stagingDirectories().isEmpty)
    }

    @Test func skipPreservesBothFiles() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file.txt", text: "new")
        _ = try fixture.file("destination/file.txt", text: "old")

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("destination"), operation: .move) { conflict in
            #expect(conflict.source == source)
            #expect(conflict.destination.lastPathComponent == "file.txt")
            return .skip
        }

        #expect(result.completed.isEmpty)
        #expect(result.skipped == [source])
        #expect(result.failures.isEmpty)
        #expect(try fixture.read("source/file.txt") == "new")
        #expect(try fixture.read("destination/file.txt") == "old")
    }

    @Test func keepBothFindsUnusedNamePreservingExtension() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/报告.md", text: "new")
        _ = try fixture.file("destination/报告.md", text: "old")
        _ = try fixture.file("destination/报告 2.md", text: "another")

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("destination"), operation: .copy) { _ in .keepBoth }

        #expect(result.completed.map(\.lastPathComponent) == ["报告 3.md"])
        #expect(result.failures.isEmpty)
        #expect(try fixture.read("destination/报告 3.md") == "new")
        #expect(try fixture.read("destination/报告.md") == "old")
        #expect(try fixture.read("source/报告.md") == "new")
    }

    @Test(arguments: TransferOperation.allCases)
    func replacePublishesNewFile(operation: TransferOperation) async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file.txt", text: "new")
        _ = try fixture.file("destination/file.txt", text: "old")

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("destination"), operation: operation) { _ in .replace }

        #expect(result.completed.count == 1)
        #expect(result.failures.isEmpty)
        #expect(try fixture.read("destination/file.txt") == "new")
        #expect(fixture.exists("source/file.txt") == (operation == .copy))
        #expect(try fixture.stagingDirectories().isEmpty)
    }

    @Test func keepBothPreservesPackageExtensionAndDottedFolderName() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let package = try fixture.folder("source/Example.app")
        let folder = try fixture.folder("source/version.1")
        _ = try fixture.folder("destination/Example.app")
        _ = try fixture.folder("destination/version.1")

        let result = await FileTransferEngine.run(sources: [package, folder], to: fixture.url("destination"), operation: .copy) { _ in .keepBoth }

        #expect(result.completed.map(\.lastPathComponent) == ["Example 2.app", "version.1 2"])
        #expect(result.failures.isEmpty)
    }

    @Test func folderReplaceDoesNotMerge() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.folder("source/folder")
        _ = try fixture.file("source/folder/new.txt", text: "new")
        _ = try fixture.file("destination/folder/old.txt", text: "old")

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("destination"), operation: .copy) { _ in .replace }

        #expect(result.completed.count == 1)
        #expect(result.failures.isEmpty)
        #expect(try fixture.read("destination/folder/new.txt") == "new")
        #expect(!fixture.exists("destination/folder/old.txt"))
        #expect(fixture.exists("source/folder/new.txt"))
    }

    @Test func cancellationKeepsCompletedItemsAndDoesNotStartRemainingItems() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let first = try fixture.file("source/first", text: "first")
        let conflict = try fixture.file("source/conflict", text: "second")
        let last = try fixture.file("source/last", text: "last")
        _ = try fixture.file("destination/conflict", text: "original")

        let result = await FileTransferEngine.run(sources: [first, conflict, last], to: fixture.url("destination"), operation: .move) { _ in .cancel }

        #expect(result.cancelled)
        #expect(result.completed.map(\.lastPathComponent) == ["first"])
        #expect(result.failures.isEmpty)
        #expect(!fixture.exists("source/first"))
        #expect(fixture.exists("source/conflict"))
        #expect(fixture.exists("source/last"))
        #expect(!fixture.exists("destination/last"))
        #expect(try fixture.read("destination/conflict") == "original")
    }

    @Test func missingSourceDoesNotStopRemainingItems() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let valid = try fixture.file("source/valid", text: "valid")
        let missing = fixture.url("source/missing")
        let destination = try fixture.folder("destination")

        let result = await FileTransferEngine.run(sources: [missing, valid], to: destination, operation: .copy) { _ in .skip }

        #expect(result.failures.map(\.source) == [missing])
        #expect(result.completed.map(\.lastPathComponent) == ["valid"])
        #expect(try fixture.read("destination/valid") == "valid")
    }

    @Test func unavailableDestinationPreservesSources() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file", text: "preserved")

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("missing"), operation: .move) { _ in .replace }

        #expect(result.completed.isEmpty)
        #expect(result.failures.count == 1)
        #expect(try fixture.read("source/file") == "preserved")
        #expect(!fixture.exists("missing"))
    }

    @Test(arguments: TransferOperation.allCases)
    func sameDirectoryIsRejectedWithoutConflictPrompt(operation: TransferOperation) async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file", text: "preserved")

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("source"), operation: operation) { _ in
            Issue.record("不应要求替换源项目本身")
            return .replace
        }

        #expect(result.completed.isEmpty)
        #expect(result.failures.count == 1)
        #expect(try fixture.read("source/file") == "preserved")
    }

    @Test func cannotPutFolderIntoItselfOrDescendantThroughSymlink() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.folder("folder")
        _ = try fixture.file("folder/child/value", text: "preserved")
        let link = fixture.url("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: fixture.url("folder/child"))

        for destination in [source, URL(filePath: source.path, directoryHint: .isDirectory), fixture.url("folder/child"), link] {
            let result = await FileTransferEngine.run(sources: [source], to: destination, operation: .move) { _ in .replace }
            #expect(result.completed.isEmpty)
            #expect(result.failures.count == 1)
            #expect(try fixture.read("folder/child/value") == "preserved")
        }
        #expect(try fixture.stagingDirectories().isEmpty)
    }

    @Test func cannotReplaceAncestorContainingSource() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.folder("parent/item/item")
        _ = try fixture.file("parent/item/item/value", text: "preserved")
        _ = try fixture.file("parent/item/other", text: "original")

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("parent"), operation: .move) { _ in .replace }

        #expect(result.failures.count == 1)
        #expect(result.completed.isEmpty)
        #expect(try fixture.read("parent/item/item/value") == "preserved")
        #expect(try fixture.read("parent/item/other") == "original")
    }

    @Test func nestedAndDuplicateSelectionTransfersParentOnly() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let parent = try fixture.folder("source/parent")
        let child = try fixture.file("source/parent/child", text: "nested")
        let destination = try fixture.folder("destination")

        let result = await FileTransferEngine.run(sources: [child, parent, parent], to: destination, operation: .move) { _ in .skip }

        #expect(result.completed.map(\.lastPathComponent) == ["parent"])
        #expect(result.skipped == [child])
        #expect(result.failures.isEmpty)
        #expect(try fixture.read("destination/parent/child") == "nested")
        #expect(!fixture.exists("destination/child"))
        #expect(!fixture.exists("source/parent"))
    }

    @Test func copiesSymbolicLinkItselfIncludingDanglingLink() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let real = try fixture.file("real", text: "original")
        let sourceDirectory = try fixture.folder("source")
        let link = sourceDirectory.appendingPathComponent("link")
        let dangling = sourceDirectory.appendingPathComponent("dangling")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        try FileManager.default.createSymbolicLink(atPath: dangling.path, withDestinationPath: "missing")
        let destination = try fixture.folder("destination")

        let result = await FileTransferEngine.run(sources: [link, dangling], to: destination, operation: .copy) { _ in .skip }

        #expect(result.completed.count == 2)
        #expect(result.failures.isEmpty)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.url("destination/link").path) == real.path)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.url("destination/dangling").path) == "missing")
        #expect(try fixture.read("real") == "original")
    }

    @Test func existingDanglingLinkIsAConflict() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file", text: "new")
        let destination = try fixture.folder("destination")
        try FileManager.default.createSymbolicLink(atPath: fixture.url("destination/file").path, withDestinationPath: "missing")

        let result = await FileTransferEngine.run(sources: [source], to: destination, operation: .copy) { _ in .keepBoth }

        #expect(result.completed.map(\.lastPathComponent) == ["file 2"])
        #expect(result.failures.isEmpty)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.url("destination/file").path) == "missing")
    }

    @Test func replacementFailureRestoresMovedSourceAndKeepsOriginalTarget() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file", text: "incoming")
        let existing = try fixture.file("destination/file", text: "original")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: existing.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: existing.path) }

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("destination"), operation: .move) { _ in .replace }

        #expect(result.completed.isEmpty)
        #expect(result.failures.count == 1)
        #expect(try fixture.read("source/file") == "incoming")
        #expect(try fixture.read("destination/file") == "original")
        #expect(try fixture.stagingDirectories().isEmpty)
    }

    @Test func unreadableIncomingFileDoesNotTouchReplacement() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file", text: "incoming")
        _ = try fixture.file("destination/file", text: "original")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: source.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: source.path) }

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("destination"), operation: .copy) { _ in .replace }

        #expect(result.completed.isEmpty)
        #expect(result.failures.count == 1)
        #expect(fixture.exists("source/file"))
        #expect(try fixture.read("destination/file") == "original")
        #expect(try fixture.stagingDirectories().isEmpty)
    }

    @Test func cleanupFailureIsWarningAfterSuccessfulReplacement() async throws {
        let fixture = try TransferFixture()
        let source = try fixture.folder("source/folder")
        _ = try fixture.file("source/folder/new", text: "incoming")
        let protected = try fixture.file("destination/folder/locked", text: "old")
        defer {
            try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: protected.path)
            for staging in (try? fixture.stagingDirectories()) ?? [] {
                try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: staging.appendingPathComponent("previous/locked").path)
            }
            fixture.cleanUp()
        }
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: protected.path)

        let result = await FileTransferEngine.run(sources: [source], to: fixture.url("destination"), operation: .copy) { _ in .replace }

        #expect(result.completed.count == 1)
        #expect(result.failures.isEmpty)
        #expect(result.warnings.count == 1)
        #expect(try fixture.read("destination/folder/new") == "incoming")
        let staging = try #require(fixture.stagingDirectories().first)
        #expect(result.warnings.first?.contains(staging.lastPathComponent) == true)
        #expect(try String(contentsOf: staging.appendingPathComponent("previous/locked"), encoding: .utf8) == "old")
    }

    @Test func undoPutsMovedItemsBackAndLeavesBlockedOnesInPlace() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let first = try fixture.file("source/a.txt", text: "a")
        let second = try fixture.file("source/b.txt", text: "b")
        let third = try fixture.file("gone/c.txt", text: "c")
        let destination = try fixture.folder("destination")

        let result = await FileTransferEngine.run(sources: [first, second, third], to: destination, operation: .move) { _ in .skip }
        #expect(result.moved.map(\.source) == [first, second, third])
        #expect(result.moved.map(\.target.lastPathComponent) == ["a.txt", "b.txt", "c.txt"])

        try fixture.file("source/b.txt", text: "newer")
        try FileManager.default.removeItem(at: fixture.url("gone"))
        let undone = FileTransferEngine.undoMove(result.moved)

        #expect(undone.restored == [first])
        #expect(undone.failures.count == 2)
        #expect(try fixture.read("source/a.txt") == "a")
        #expect(try fixture.read("source/b.txt") == "newer")
        #expect(try fixture.read("destination/b.txt") == "b")
        #expect(try fixture.read("destination/c.txt") == "c")
        #expect(!fixture.exists("destination/a.txt"))
    }

    @Test func undoLeavesAReplacementAtTheDestination() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let source = try fixture.file("source/file.txt", text: "original")
        let destination = try fixture.folder("destination")
        let result = await FileTransferEngine.run(sources: [source], to: destination, operation: .move) { _ in .skip }
        let target = try #require(result.moved.first?.target)
        try FileManager.default.moveItem(at: target, to: fixture.url("destination/renamed.txt"))
        try fixture.file("destination/file.txt", text: "replacement")

        let undone = FileTransferEngine.undoMove(result.moved)

        #expect(undone.restored.isEmpty)
        #expect(undone.failures.map(\.source) == [target])
        #expect(!fixture.exists("source/file.txt"))
        #expect(try fixture.read("destination/file.txt") == "replacement")
        #expect(try fixture.read("destination/renamed.txt") == "original")
    }

    @Test func undoChecksTheLinkItselfAndKeepsInPlaceEdits() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let file = try fixture.file("source/file.txt", text: "original")
        let link = fixture.url("source/link")
        let destination = try fixture.folder("destination")
        let referent = try fixture.file("referent", text: "unchanged")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: referent)
        let result = await FileTransferEngine.run(sources: [file, link], to: destination, operation: .move) { _ in .skip }
        let target = fixture.url("destination/link")
        try FileManager.default.moveItem(at: target, to: fixture.url("destination/renamed"))
        try FileManager.default.createSymbolicLink(at: target, withDestinationURL: referent)
        try fixture.file("destination/file.txt", text: "edited")

        let undone = FileTransferEngine.undoMove(result.moved)

        #expect(undone.restored == [file])
        #expect(undone.failures.map(\.source) == [target])
        #expect(try fixture.read("source/file.txt") == "edited")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: target.path) == referent.path)
    }

    @Test func copyRecordsNothingToUndo() async throws {
        let fixture = try TransferFixture()
        defer { fixture.cleanUp() }
        let file = try fixture.file("source/a.txt", text: "a")
        let result = await FileTransferEngine.run(sources: [file], to: try fixture.folder("destination"), operation: .copy) { _ in .skip }
        #expect(result.completed.count == 1)
        #expect(result.moved.isEmpty)
    }
}

private struct TransferFixture: Sendable {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("RightHandTransferTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    }

    func url(_ path: String) -> URL { root.appendingPathComponent(path) }

    @discardableResult func folder(_ path: String) throws -> URL {
        let result = url(path)
        try FileManager.default.createDirectory(at: result, withIntermediateDirectories: true)
        return result
    }

    @discardableResult func file(_ path: String, text: String) throws -> URL {
        let result = url(path)
        try FileManager.default.createDirectory(at: result.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: result)
        return result
    }

    func read(_ path: String) throws -> String { try String(contentsOf: url(path), encoding: .utf8) }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: url(path).path) }

    func stagingDirectories() throws -> [URL] {
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        return (enumerator?.allObjects as? [URL] ?? []).filter { $0.lastPathComponent.hasPrefix(".righthand-transfer-") }
    }

    func cleanUp() { try? FileManager.default.removeItem(at: root) }
}
