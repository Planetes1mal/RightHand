import Foundation

/// 「复制路径」支持的格式。
public enum PathFormat: String, CaseIterable, Codable, Sendable {
    /// `/Users/roy-h/Codes/RightHand`
    case fullPath
    /// `~/Codes/RightHand`
    case tildePath
    /// `notes.md`
    case name
    /// `notes`
    case nameWithoutExtension
    /// 所在文件夹的完整路径
    case parentPath
    /// `'/Users/roy-h/My Files/a.txt'`，可以直接粘贴到终端
    case shellEscaped
    /// `file:///Users/roy-h/Codes/RightHand/`
    case fileURL
    /// 从 Git 仓库根目录或指定文件夹算起。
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
    /// 按指定格式把多个路径拼成一段文本，多选时默认每行一个。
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

    /// 文件 URL 对应的路径，去掉文件夹末尾的 `/`（根目录除外）。
    ///
    /// 访达返回的文件夹 URL 末尾带 `/`，直接取路径会得到 `/Users/a/`，复制给用户时不好看。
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
            return "'" + path.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
        case .fileURL:
            let hint: URL.DirectoryHint = url.hasDirectoryPath ? .isDirectory : .notDirectory
            return URL(filePath: path, directoryHint: hint).absoluteString
        case .relativePath:
            throw CopyFormattingError.settingsRequired
        }
    }
}

public enum RealUser {
    /// 当前用户真正的主目录。
    ///
    /// 沙盒里的 `NSHomeDirectory()` 返回的是容器目录（`~/Library/Containers/…`），不能用来缩写路径。
    public static var homeDirectory: String {
        if let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir {
            return String(cString: directory)
        }
        return NSHomeDirectory()
    }
}
