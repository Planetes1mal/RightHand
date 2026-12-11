import Foundation

public enum PathFormat: String, CaseIterable, Codable, Sendable {
    case fullPath
    case tildePath
    case name
    case nameWithoutExtension
    case parentPath
    case shellEscaped
    case fileURL
    case relativePath

    public var title: String {
        switch self {
        case .fullPath: localized("完整路径")
        case .tildePath: localized("以 ~ 开头的路径")
        case .name: localized("名称")
        case .nameWithoutExtension: localized("名称（不含扩展名）")
        case .parentPath: localized("所在文件夹的路径")
        case .shellEscaped: localized("终端里可用的路径（带引号）")
        case .fileURL: localized("文件 URL")
        case .relativePath: localized("相对路径")
        }
    }

}

public enum PathFormatter {
    public static func string(
        for urls: [URL],
        format: PathFormat,
        separator: String = "\n",
        homeDirectory: String = RealUser.homeDirectory
    ) throws -> String {
        guard format != .relativePath else { throw CopyFormattingError.settingsRequired }
        return try urls.map { try string(for: $0, format: format, homeDirectory: homeDirectory) }
            .joined(separator: separator)
    }

    public static func path(of url: URL) -> String {
        var path = url.standardizedFileURL.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }

    static func string(for url: URL, format: PathFormat, homeDirectory: String) throws -> String {
        let path = path(of: url)
        switch format {
        case .fullPath:
            return path
        case .tildePath:
            if path == homeDirectory { return "~" }
            if path.hasPrefix(homeDirectory + "/") { return "~" + path.dropFirst(homeDirectory.count) }
            return path
        case .name:
            return url.lastPathComponent
        case .nameWithoutExtension:
            return url.deletingPathExtension().lastPathComponent
        case .parentPath:
            return self.path(of: url.deletingLastPathComponent())
        case .shellEscaped:
            return "'" + path.replacingOccurrences(of: "'", with: #"'\''"#, options: .literal) + "'"
        case .fileURL:
            let hint: URL.DirectoryHint = url.hasDirectoryPath ? .isDirectory : .notDirectory
            return URL(filePath: path, directoryHint: hint).absoluteString
        case .relativePath:
            throw CopyFormattingError.settingsRequired
        }
    }
}

public enum RealUser {
    public static var homeDirectory: String {
        if let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir {
            return String(cString: directory)
        }
        return NSHomeDirectory()
    }
}
