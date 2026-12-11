import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct FileNamingTests {
    @Test(arguments: [
        ("未命名.md", NewItemKind.file(.markdown), NSRange(location: 0, length: 3)),
        ("未命名 2.md", .file(.markdown), NSRange(location: 0, length: 5)),
        ("未命名.docx", .file(.word), NSRange(location: 0, length: 3)),
        ("报告.MD", .file(.markdown), NSRange(location: 0, length: 2)),
        ("📝笔记.md", .file(.markdown), NSRange(location: 0, length: 4)),
        ("未命名文件夹", .folder, NSRange(location: 0, length: 6)),
        ("文件夹.md", .folder, NSRange(location: 0, length: 6)),
    ])
    func selectsStemUsingUTF16(name: String, kind: NewItemKind, expected: NSRange) {
        #expect(FileNaming.initialSelectionRange(for: name, kind: kind) == expected)
    }

    @Test func defaultNamesAndNumbering() {
        #expect(FileNaming.suggestedName(for: .folder, existingNames: []) == "未命名文件夹")
        #expect(FileNaming.suggestedName(for: .file(.markdown), existingNames: []) == "未命名.md")
        #expect(FileNaming.suggestedName(for: .file(.word), existingNames: []) == "未命名.docx")
        #expect(FileNaming.suggestedName(for: .file(.markdown), existingNames: ["未命名.MD", "未命名 2.md"]) == "未命名 3.md")
        #expect(FileNaming.suggestedName(for: .folder, existingNames: ["未命名文件夹", "未命名文件夹 2"]) == "未命名文件夹 3")
        #expect(FileNaming.suggestedName(for: .file(.word), existingNames: ["未命名.DOCX", "未命名 3.docx"]) == "未命名 2.docx")
    }

    @Test(arguments: [
        ("笔记", "笔记.md"), ("笔记.MD", "笔记.MD"), ("笔记.txt", "笔记.txt.md"),
        (" \n笔记 \t", "笔记.md"), ("报告.docx", "报告.docx.md"),
    ])
    func resolvesMarkdown(input: String, expected: String) {
        #expect(FileNaming.resolve(input, for: .file(.markdown)) == .success(expected))
    }

    @Test func resolvesFolderAndWord() {
        #expect(FileNaming.resolve("文件夹.md", for: .folder) == .success("文件夹.md"))
        #expect(FileNaming.resolve("报告", for: .file(.word)) == .success("报告.docx"))
        #expect(FileNaming.resolve("报告.DOCX", for: .file(.word)) == .success("报告.DOCX"))
    }

    @Test(arguments: [
        ("", NamingError.empty), (" \t\n", .empty), ("a/b", .invalidSeparator),
        ("a:b", .invalidSeparator), (".隐藏", .hidden), (" .隐藏 ", .hidden),
        ("a/\u{0301}b", .invalidSeparator), ("a:\u{0301}b", .invalidSeparator), (".\u{0301}隐藏", .hidden),
    ])
    func rejectsInvalidNames(input: String, expected: NamingError) {
        #expect(FileNaming.resolve(input, for: .file(.markdown)) == .failure(expected))
    }

    @Test func validatesUTF8LengthIncludingAddedExtension() {
        let ascii = String(repeating: "a", count: 255)
        #expect(FileNaming.resolve(ascii, for: .folder) == .success(ascii))
        #expect(FileNaming.resolve(ascii + "a", for: .folder) == .failure(.tooLong))
        let markdown = String(repeating: "a", count: 252)
        #expect(FileNaming.resolve(markdown, for: .file(.markdown)) == .success(markdown + ".md"))
        #expect(FileNaming.resolve(markdown + "a", for: .file(.markdown)) == .failure(.tooLong))
        let chinese = String(repeating: "字", count: 84)
        #expect(FileNaming.resolve(chinese, for: .file(.markdown)) == .success(chinese + ".md"))
        #expect(FileNaming.resolve(chinese + "字", for: .file(.markdown)) == .failure(.tooLong))
        #expect(FileNaming.resolve(String(repeating: "a", count: 251), for: .file(.word)) == .failure(.tooLong))
    }
}
