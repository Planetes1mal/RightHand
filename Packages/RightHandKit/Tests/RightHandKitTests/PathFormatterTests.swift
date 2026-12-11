import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct PathFormatterTests {
    let home = "/Users/tester"
    let file = URL(filePath: "/Users/tester/Codes/My App/notes.final.md")
    let folder = URL(filePath: "/Users/tester/Codes/RightHand/", directoryHint: .isDirectory)

    func format(_ urls: [URL], _ format: PathFormat) throws -> String {
        try PathFormatter.string(for: urls, format: format, homeDirectory: home)
    }

    @Test func fullPathDropsTrailingSlash() throws {
        #expect(try format([folder], .fullPath) == "/Users/tester/Codes/RightHand")
        #expect(try format([file], .fullPath) == "/Users/tester/Codes/My App/notes.final.md")
    }

    @Test func rootStaysRoot() throws {
        #expect(try format([URL(filePath: "/", directoryHint: .isDirectory)], .fullPath) == "/")
    }

    @Test func tildePath() throws {
        #expect(try format([folder], .tildePath) == "~/Codes/RightHand")
        #expect(try format([URL(filePath: home, directoryHint: .isDirectory)], .tildePath) == "~")
    }

    @Test func tildeOnlyReplacesWholeDirectory() throws {
        let other = URL(filePath: "/Users/tester2/a.txt")
        #expect(try format([other], .tildePath) == "/Users/tester2/a.txt")
    }

    @Test func names() throws {
        #expect(try format([file], .name) == "notes.final.md")
        #expect(try format([file], .nameWithoutExtension) == "notes.final")
        #expect(try format([folder], .name) == "RightHand")
    }

    @Test func parentPath() throws {
        #expect(try format([file], .parentPath) == "/Users/tester/Codes/My App")
        #expect(try format([folder], .parentPath) == "/Users/tester/Codes")
    }

    @Test func shellEscaped() throws {
        #expect(try format([file], .shellEscaped) == "'/Users/tester/Codes/My App/notes.final.md'")
        let quoted = URL(filePath: "/tmp/it's here")
        #expect(try format([quoted], .shellEscaped) == #"'/tmp/it'\''s here'"#)
        let combined = URL(filePath: "/tmp/a'\u{0301}b")
        #expect(try format([combined], .shellEscaped) == "'/tmp/a'\\''\u{0301}b'")
    }

    @Test func fileURL() throws {
        #expect(try format([file], .fileURL) == "file:///Users/tester/Codes/My%20App/notes.final.md")
        #expect(try format([folder], .fileURL) == "file:///Users/tester/Codes/RightHand/")
    }

    @Test func multipleSelectionUsesOneLineEach() throws {
        #expect(try format([folder, file], .name) == "RightHand\nnotes.final.md")
        let spaced = try PathFormatter.string(for: [folder, file], format: .name, separator: " ", homeDirectory: home)
        #expect(spaced == "RightHand notes.final.md")
    }

    @Test func relativePathRequiresSettings() {
        #expect(throws: CopyFormattingError.settingsRequired) {
            try PathFormatter.string(for: [file], format: .relativePath, homeDirectory: home)
        }
    }
}
