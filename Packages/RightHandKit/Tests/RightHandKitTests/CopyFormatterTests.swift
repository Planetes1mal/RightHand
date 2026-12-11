import Foundation
import Testing
@testable import RightHandKit

@Suite(.language(.simplifiedChinese))
struct CopyFormatterTests {
    private let home = "/Users/tester"
    private let repository = "/Users/tester/Projects/RightHand"
    private var file: URL { URL(filePath: repository + "/docs/设计.md") }

    private func fileSystem(gitMarkers: Set<String> = [], folders: Set<String> = [], packages: Set<String> = []) -> CopyFileSystem {
        CopyFileSystem(
            exists: { gitMarkers.contains(PathFormatter.path(of: $0)) },
            isDirectory: { folders.contains(PathFormatter.path(of: $0)) || packages.contains(PathFormatter.path(of: $0)) },
            isPackage: { packages.contains(PathFormatter.path(of: $0)) }
        )
    }

    private func relative(
        _ urls: [URL], settings: RelativePathSettings = .init(), fileSystem: CopyFileSystem
    ) throws -> CopyFormattingResult {
        try CopyFormatter.format(
            for: urls, format: .relativePath,
            settings: CopyPathSettings(relativePath: settings), fileSystem: fileSystem, homeDirectory: home
        )
    }

    @Test(arguments: [
        (PathFormat.fullPath, "/Users/tester/Projects/RightHand/docs/设计.md"),
        (.tildePath, "~/Projects/RightHand/docs/设计.md"),
        (.name, "设计.md"),
        (.nameWithoutExtension, "设计"),
        (.parentPath, "/Users/tester/Projects/RightHand/docs"),
        (.shellEscaped, "'/Users/tester/Projects/RightHand/docs/设计.md'"),
        (.fileURL, "file:///Users/tester/Projects/RightHand/docs/%E8%AE%BE%E8%AE%A1.md"),
        (.relativePath, "docs/设计.md"),
    ])
    func eightBuiltInFormats(format: PathFormat, expected: String) throws {
        let result = try CopyFormatter.format(
            for: [file], format: .builtIn(format), settings: CopyPathSettings(),
            fileSystem: fileSystem(gitMarkers: [repository + "/.git"]), homeDirectory: home
        )
        #expect(result.text == expected)
        #expect(!result.usedFallback)
    }

    @Test func nearestGitRootWinsAndGitMarkerCanBeAFile() throws {
        let fs = fileSystem(gitMarkers: ["/Users/tester/.git", repository + "/.git"])
        #expect(try relative([file], fileSystem: fs).text == "docs/设计.md")
        let nested = URL(filePath: repository + "/module/source.swift")
        let worktree = fileSystem(gitMarkers: [repository + "/.git", repository + "/module/.git"])
        #expect(try relative([nested], fileSystem: worktree).text == "source.swift")
    }

    @Test func directoryStartsAtItselfButPackageStartsAtParent() throws {
        let root = URL(filePath: repository, directoryHint: .isDirectory)
        let fs = fileSystem(gitMarkers: [repository + "/.git"], folders: [repository])
        #expect(try relative([root], fileSystem: fs).text == ".")
        let packagePath = repository + "/Demo.app"
        let package = URL(filePath: packagePath, directoryHint: .isDirectory)
        let packageFS = fileSystem(
            gitMarkers: [repository + "/.git", packagePath + "/.git"], packages: [packagePath]
        )
        #expect(try relative([package], fileSystem: packageFS).text == "Demo.app")
    }

    @Test func configuredFolderSupportsChildAndFolderItself() throws {
        let settings = RelativePathSettings(base: .folder, folder: repository, fallback: .skip)
        #expect(try relative([file], settings: settings, fileSystem: fileSystem()).text == "docs/设计.md")
        #expect(try relative([URL(filePath: repository, directoryHint: .isDirectory)], settings: settings, fileSystem: fileSystem()).text == ".")
        let root = RelativePathSettings(base: .folder, folder: "/", fallback: .skip)
        #expect(try relative([file], settings: root, fileSystem: fileSystem()).text == "Users/tester/Projects/RightHand/docs/设计.md")
    }

    @Test func configuredFolderMatchesWholeDirectoryOnly() {
        let outside = URL(filePath: repository + "Extra/a.txt")
        let settings = RelativePathSettings(base: .folder, folder: repository, fallback: .skip)
        #expect(throws: CopyFormattingError.notInFolder(name: "a.txt", folderName: "RightHand")) {
            try relative([outside], settings: settings, fileSystem: fileSystem())
        }
    }

    @Test func missingConfiguredFolderProducesItsReason() {
        let settings = RelativePathSettings(base: .folder, fallback: .skip)
        #expect(throws: CopyFormattingError.folderNotSelected) {
            try relative([file], settings: settings, fileSystem: fileSystem())
        }
    }

    @Test func missingGitRootUsesEachFallback() throws {
        let full = try relative([file], fileSystem: fileSystem())
        #expect(full.text == PathFormatter.path(of: file))
        #expect(full.usedFallback)
        let tilde = try relative([file], settings: RelativePathSettings(fallback: .tildePath), fileSystem: fileSystem())
        #expect(tilde.text == "~/Projects/RightHand/docs/设计.md")
        #expect(tilde.usedFallback)
        #expect(throws: CopyFormattingError.notInGit(name: "设计.md")) {
            try relative([file], settings: RelativePathSettings(fallback: .skip), fileSystem: fileSystem())
        }
    }

    @Test func missingConfiguredFolderUsesChosenFallback() throws {
        let settings = RelativePathSettings(base: .folder, fallback: .tildePath)
        let result = try relative([file], settings: settings, fileSystem: fileSystem())
        #expect(result.text == "~/Projects/RightHand/docs/设计.md")
        #expect(result.usedFallback)
    }

    @Test func templateExpandsEveryVariableAndPreservesUnknownTokens() throws {
        let custom = CustomCopyFormat(id: "all", name: "全部", template: "{path}|{tilde}|{name}|{stem}|{ext}|{dir}|{url}|{rel}|{unknown}")
        let result = try CopyFormatter.format(
            for: [file], format: .custom("all"), settings: CopyPathSettings(customFormats: [custom]),
            fileSystem: fileSystem(gitMarkers: [repository + "/.git"]), homeDirectory: home
        )
        #expect(result.text == "/Users/tester/Projects/RightHand/docs/设计.md|~/Projects/RightHand/docs/设计.md|设计.md|设计|md|/Users/tester/Projects/RightHand/docs|file:///Users/tester/Projects/RightHand/docs/%E8%AE%BE%E8%AE%A1.md|docs/设计.md|{unknown}")
        #expect(!result.usedFallback)
    }

    @Test func templatesUseOneLinePerItemAndEmptyExtension() throws {
        let custom = CustomCopyFormat(id: "names", name: "名字", template: "{name}|{stem}|{ext}")
        let result = try CopyFormatter.format(
            for: [file, URL(filePath: repository + "/LICENSE"), URL(filePath: repository + "/docs/", directoryHint: .isDirectory)],
            format: .custom("names"), settings: CopyPathSettings(customFormats: [custom]),
            fileSystem: fileSystem(), homeDirectory: home
        )
        #expect(result.text == "设计.md|设计|md\nLICENSE|LICENSE|\ndocs|docs|")
    }

    @Test func templateWithoutRelativeTokenDoesNotNeedRelativeBase() throws {
        let custom = CustomCopyFormat(id: "name", name: "名称", template: "[{name}]({path})")
        let settings = CopyPathSettings(relativePath: RelativePathSettings(fallback: .skip), customFormats: [custom])
        let result = try CopyFormatter.format(for: [file], format: .custom("name"), settings: settings, fileSystem: fileSystem(), homeDirectory: home)
        #expect(result.text == "[设计.md](/Users/tester/Projects/RightHand/docs/设计.md)")
        #expect(!result.usedFallback)
    }

    @Test func literalBracesDoNotHideTemplateVariables() throws {
        let template = #"{"file":"{name}","type":"{ext}","other":"{unknown}"}"#
        let custom = CustomCopyFormat(id: "json", name: "JSON", template: template)
        let result = try CopyFormatter.format(
            for: [file], format: .custom("json"), settings: CopyPathSettings(customFormats: [custom]),
            fileSystem: fileSystem(), homeDirectory: home
        )
        #expect(result.text == #"{"file":"设计.md","type":"md","other":"{unknown}"}"#)
    }

    @Test func insertedValuesAreNotExpandedAgain() throws {
        let custom = CustomCopyFormat(id: "literal", name: "名称", template: "{name}")
        let result = try CopyFormatter.format(
            for: [URL(filePath: repository + "/{path}.txt")], format: .custom("literal"),
            settings: CopyPathSettings(customFormats: [custom]), fileSystem: fileSystem(), homeDirectory: home
        )
        #expect(result.text == "{path}.txt")
    }

    @Test func relativeTemplateUsesSameFallbackAndFailureRules() throws {
        let custom = CustomCopyFormat(id: "relative", name: "相对", template: "<{rel}>")
        var settings = CopyPathSettings(relativePath: RelativePathSettings(fallback: .tildePath), customFormats: [custom])
        let result = try CopyFormatter.format(for: [file], format: .custom("relative"), settings: settings, fileSystem: fileSystem(), homeDirectory: home)
        #expect(result.text == "<~/Projects/RightHand/docs/设计.md>")
        #expect(result.usedFallback)
        settings.relativePath.fallback = .skip
        #expect(throws: CopyFormattingError.notInGit(name: "设计.md")) {
            try CopyFormatter.format(for: [file], format: .custom("relative"), settings: settings, fileSystem: fileSystem(), homeDirectory: home)
        }
    }

    @Test func oneInvalidItemFailsTheWholeSelection() {
        #expect(throws: CopyFormattingError.notInGit(name: "outside.txt")) {
            try relative(
                [file, URL(filePath: "/outside.txt")], settings: RelativePathSettings(fallback: .skip),
                fileSystem: fileSystem(gitMarkers: [repository + "/.git"])
            )
        }
    }

    @Test func missingAndEmptyCustomFormatsFail() {
        #expect(throws: CopyFormattingError.missingCustomFormat) {
            try CopyFormatter.format(for: [file], format: .custom("missing"), settings: CopyPathSettings(), fileSystem: fileSystem(), homeDirectory: home)
        }
        let empty = CustomCopyFormat(id: "empty", name: "空", template: "")
        #expect(throws: CopyFormattingError.emptyTemplate) {
            try CopyFormatter.format(for: [file], format: .custom("empty"), settings: CopyPathSettings(customFormats: [empty]), fileSystem: fileSystem(), homeDirectory: home)
        }
    }
}
