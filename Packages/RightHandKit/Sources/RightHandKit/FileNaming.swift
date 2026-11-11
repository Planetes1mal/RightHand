import Foundation

public enum NewItemKind: Sendable, Equatable {
    case folder
    case file(FileTemplate)

    public var title: String {
        switch self {
        case .folder: localized("文件夹")
        case .file(let template): template.title
        }
    }

    public var baseName: String {
        switch self {
        case .folder: localized("未命名文件夹")
        case .file(let template): template.baseName
        }
    }

    public var fileExtension: String? {
        switch self {
        case .folder: nil
        case .file(let template): template.fileExtension
        }
    }
}

public enum NamingError: Error, LocalizedError, Sendable, Equatable {
    case empty, invalidSeparator, hidden, tooLong

    public var errorDescription: String? {
        switch self {
        case .empty: localized("名称不能为空")
        case .invalidSeparator: localized("名称里不能有 / 或 :")
        case .hidden: localized("以 . 开头的项目会被隐藏，请换个名字")
        case .tooLong: localized("名称太长了")
        }
    }
}

public enum FileNaming {
    /// AppKit 的文字选区使用 UTF-16 下标；文件只选基本名，文件夹选整个名称。
    public static func initialSelectionRange(for name: String, kind: NewItemKind) -> NSRange {
        let end = kind.fileExtension.flatMap {
            name.range(of: ".\($0)", options: [.caseInsensitive, .anchored, .backwards])?.lowerBound
        } ?? name.endIndex
        return NSRange(name.startIndex..<end, in: name)
    }

    public static func suggestedName(for kind: NewItemKind, existingNames: Set<String>) -> String {
        let existing = Set(existingNames.map { $0.lowercased() })
        var number = 1
        while true {
            let base = number == 1 ? kind.baseName : "\(kind.baseName) \(number)"
            let candidate = kind.fileExtension.map { "\(base).\($0)" } ?? base
            if !existing.contains(candidate.lowercased()) { return candidate }
            number += 1
        }
    }

    /// 校验最终的文件名；重名需要后台服务读取目标文件夹后检查。
    public static func resolve(_ input: String, for kind: NewItemKind) -> Result<String, NamingError> {
        var name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return .failure(.empty) }
        guard !name.contains("/"), !name.contains(":") else { return .failure(.invalidSeparator) }
        guard !name.hasPrefix(".") else { return .failure(.hidden) }
        if let fileExtension = kind.fileExtension, !name.lowercased().hasSuffix(".\(fileExtension)") {
            name += ".\(fileExtension)"
        }
        guard name.utf8.count <= 255 else { return .failure(.tooLong) }
        return .success(name)
    }
}
