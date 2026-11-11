import Foundation

/// 文件系统查询集中注入，示例和测试无需访问真实目录。
public struct CopyFileSystem: Sendable {
    public var exists: @Sendable (URL) -> Bool
    public var isDirectory: @Sendable (URL) -> Bool
    public var isPackage: @Sendable (URL) -> Bool

    public init(
        exists: @escaping @Sendable (URL) -> Bool,
        isDirectory: @escaping @Sendable (URL) -> Bool,
        isPackage: @escaping @Sendable (URL) -> Bool
    ) {
        self.exists = exists
        self.isDirectory = isDirectory
        self.isPackage = isPackage
    }

    public static let live = CopyFileSystem(
        exists: { FileManager.default.fileExists(atPath: PathFormatter.path(of: $0)) },
        isDirectory: { url in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: PathFormatter.path(of: url), isDirectory: &isDirectory)
                && isDirectory.boolValue
        },
        isPackage: { (try? $0.resourceValues(forKeys: [.isPackageKey]).isPackage) == true }
    )
}

public struct CopyFormattingResult: Sendable, Equatable {
    public let text: String
    public let usedFallback: Bool

    public init(text: String, usedFallback: Bool = false) {
        self.text = text
        self.usedFallback = usedFallback
    }
}

public enum CopyFormattingError: Error, LocalizedError, Equatable {
    case settingsRequired
    case missingCustomFormat
    case emptyTemplate
    case notInGit(name: String)
    case notInFolder(name: String, folderName: String)
    case folderNotSelected

    public var errorDescription: String? {
        switch self {
        case .settingsRequired: localized("相对路径需要复制路径设置，请使用统一格式化入口。")
        case .missingCustomFormat: localized("没有复制：这个复制格式已经删除了。")
        case .emptyTemplate: localized("没有复制：这个复制格式的模板是空的。")
        case .notInGit(let name): localized("没有复制：「\(name)」不在 Git 仓库里。")
        case .notInFolder(let name, let folderName): localized("没有复制：「\(name)」不在「\(folderName)」文件夹里。")
        case .folderNotSelected: localized("没有复制：还没有选择相对路径从哪个文件夹算起。")
        }
    }
}

/// 所有复制和设置示例共用的入口；整体成功后调用端才可以改剪贴板。
public enum CopyFormatter {
    public static func format(
        for urls: [URL],
        format: CopyFormat,
        settings: CopyPathSettings,
        fileSystem: CopyFileSystem = .live,
        homeDirectory: String = RealUser.homeDirectory
    ) throws -> CopyFormattingResult {
        let results: [CopyFormattingResult]
        switch format {
        case .builtIn(.relativePath):
            results = try urls.map {
                try relativePath(for: $0, settings: settings.relativePath, fileSystem: fileSystem, homeDirectory: homeDirectory)
            }
        case .builtIn(let builtIn):
            return CopyFormattingResult(text: try PathFormatter.string(for: urls, format: builtIn, homeDirectory: homeDirectory))
        case .custom(let id):
            guard let custom = settings.customFormat(id: id) else { throw CopyFormattingError.missingCustomFormat }
            guard !custom.template.isEmpty else { throw CopyFormattingError.emptyTemplate }
            results = try urls.map {
                try expand(custom.template, for: $0, settings: settings.relativePath, fileSystem: fileSystem, homeDirectory: homeDirectory)
            }
        }
        return CopyFormattingResult(text: results.map(\.text).joined(separator: "\n"), usedFallback: results.contains { $0.usedFallback })
    }

    private static func relativePath(
        for url: URL,
        settings: RelativePathSettings,
        fileSystem: CopyFileSystem,
        homeDirectory: String
    ) throws -> CopyFormattingResult {
        let path = PathFormatter.path(of: url)
        let failure: CopyFormattingError
        switch settings.base {
        case .gitRoot:
            let isFolder = fileSystem.isDirectory(url) && !fileSystem.isPackage(url)
            var directory = isFolder
                ? URL(filePath: path, directoryHint: .isDirectory)
                : URL(filePath: path, directoryHint: .notDirectory).deletingLastPathComponent()
            while true {
                if fileSystem.exists(directory.appending(path: ".git")) {
                    let root = PathFormatter.path(of: directory)
                    if let relative = pathRelativeToRoot(path, root: root) {
                        return CopyFormattingResult(text: relative)
                    }
                }
                if PathFormatter.path(of: directory) == "/" { break }
                directory.deleteLastPathComponent()
            }
            failure = .notInGit(name: url.lastPathComponent)
        case .folder:
            if let folder = settings.folder, !folder.isEmpty {
                let rootURL = URL(filePath: folder, directoryHint: .isDirectory)
                if let relative = pathRelativeToRoot(path, root: PathFormatter.path(of: rootURL)) {
                    return CopyFormattingResult(text: relative)
                }
                failure = .notInFolder(name: url.lastPathComponent, folderName: rootURL.lastPathComponent)
            } else {
                failure = .folderNotSelected
            }
        }

        switch settings.fallback {
        case .fullPath:
            return CopyFormattingResult(text: path, usedFallback: true)
        case .tildePath:
            return CopyFormattingResult(text: try PathFormatter.string(for: url, format: .tildePath, homeDirectory: homeDirectory), usedFallback: true)
        case .skip:
            throw failure
        }
    }

    private static func pathRelativeToRoot(_ path: String, root: String) -> String? {
        if path == root { return "." }
        let prefix = root == "/" ? "/" : root + "/"
        guard path.hasPrefix(prefix) else { return nil }
        return String(path.dropFirst(prefix.count))
    }

    private static func expand(
        _ template: String,
        for url: URL,
        settings: RelativePathSettings,
        fileSystem: CopyFileSystem,
        homeDirectory: String
    ) throws -> CopyFormattingResult {
        var text = ""
        var cursor = template.startIndex
        var relative: CopyFormattingResult?

        // 只扫描模板本身，插入的文件名或路径不再作为模板展开。
        while let opening = template[cursor...].firstIndex(of: "{"),
              let closing = template[template.index(after: opening)...].firstIndex(of: "}") {
            text.append(contentsOf: template[cursor..<opening])
            let token = String(template[template.index(after: opening)..<closing])
            let replacement: String
            switch token {
            case "path": replacement = PathFormatter.path(of: url)
            case "tilde": replacement = try PathFormatter.string(for: url, format: .tildePath, homeDirectory: homeDirectory)
            case "name": replacement = url.lastPathComponent
            case "stem": replacement = url.deletingPathExtension().lastPathComponent
            case "ext": replacement = url.pathExtension
            case "dir": replacement = PathFormatter.path(of: url.deletingLastPathComponent())
            case "url": replacement = try PathFormatter.string(for: url, format: .fileURL, homeDirectory: homeDirectory)
            case "rel":
                let result = try relative ?? relativePath(for: url, settings: settings, fileSystem: fileSystem, homeDirectory: homeDirectory)
                relative = result
                replacement = result.text
            default: replacement = String(template[opening...closing])
            }
            text += replacement
            cursor = template.index(after: closing)
        }
        text.append(contentsOf: template[cursor...])
        return CopyFormattingResult(text: text, usedFallback: relative?.usedFallback ?? false)
    }
}
