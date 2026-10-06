import Foundation
import Testing
@testable import RightHandKit

struct PathFormatterTests {
    let home = "/Users/tester"
    let file = URL(filePath: "/Users/tester/Codes/My App/notes.final.md")
    // 访达返回的文件夹 URL 末尾带 /
    let folder = URL(filePath: "/Users/tester/Codes/RightHand/", directoryHint: .isDirectory)

    func format(_ urls: [URL], _ format: PathFormat) -> String {
        PathFormatter.string(for: urls, format: format, homeDirectory: home)
    }

    @Test func fullPathDropsTrailingSlash() {
        #expect(format([folder], .fullPath) == "/Users/tester/Codes/RightHand")
        #expect(format([file], .fullPath) == "/Users/tester/Codes/My App/notes.final.md")
    }

    @Test func rootStaysRoot() {
        #expect(format([URL(filePath: "/", directoryHint: .isDirectory)], .fullPath) == "/")
    }

    @Test func tildePath() {
        #expect(format([folder], .tildePath) == "~/Codes/RightHand")
        #expect(format([URL(filePath: home, directoryHint: .isDirectory)], .tildePath) == "~")
    }

    @Test func tildeOnlyReplacesWholeDirectory() {
        // /Users/tester2 不是 /Users/tester 的子目录
        let other = URL(filePath: "/Users/tester2/a.txt")
        #expect(format([other], .tildePath) == "/Users/tester2/a.txt")
    }

    @Test func names() {
        #expect(format([file], .name) == "notes.final.md")
        #expect(format([file], .nameWithoutExtension) == "notes.final")
        #expect(format([folder], .name) == "RightHand")
    }

    @Test func parentPath() {
        #expect(format([file], .parentPath) == "/Users/tester/Codes/My App")
        #expect(format([folder], .parentPath) == "/Users/tester/Codes")
    }

    @Test func shellEscaped() {
        #expect(format([file], .shellEscaped) == "'/Users/tester/Codes/My App/notes.final.md'")
        let quoted = URL(filePath: "/tmp/it's here")
        #expect(format([quoted], .shellEscaped) == #"'/tmp/it'\''s here'"#)
    }

    @Test func fileURL() {
        #expect(format([file], .fileURL) == "file:///Users/tester/Codes/My%20App/notes.final.md")
        #expect(format([folder], .fileURL) == "file:///Users/tester/Codes/RightHand/")
    }

    @Test func multipleSelectionUsesOneLineEach() {
        #expect(format([folder, file], .name) == "RightHand\nnotes.final.md")
        let spaced = PathFormatter.string(for: [folder, file], format: .name, separator: " ", homeDirectory: home)
        #expect(spaced == "RightHand notes.final.md")
    }
}
