import Foundation

/// 内置和自定义复制格式共用的标识。JSON 沿用内置格式的 rawValue。
public enum CopyFormat: RawRepresentable, Codable, Hashable, Sendable {
    case builtIn(PathFormat)
    case custom(String)

    public init?(rawValue: String) {
        if let format = PathFormat(rawValue: rawValue) {
            self = .builtIn(format)
        } else if rawValue.hasPrefix("custom."), rawValue.count > "custom.".count {
            self = .custom(String(rawValue.dropFirst("custom.".count)))
        } else {
            return nil
        }
    }

    public var rawValue: String {
        switch self {
        case .builtIn(let format): format.rawValue
        case .custom(let id): "custom.\(id)"
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        guard let format = Self(rawValue: rawValue) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "不认识的复制格式：\(rawValue)")
        }
        self = format
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public static let fullPath = Self.builtIn(.fullPath)
    public static let tildePath = Self.builtIn(.tildePath)
    public static let name = Self.builtIn(.name)
    public static let nameWithoutExtension = Self.builtIn(.nameWithoutExtension)
    public static let parentPath = Self.builtIn(.parentPath)
    public static let shellEscaped = Self.builtIn(.shellEscaped)
    public static let fileURL = Self.builtIn(.fileURL)
    public static let relativePath = Self.builtIn(.relativePath)
}

public enum CopyNoticeStyle: String, Codable, Sendable, CaseIterable {
    case content, short, off
}

public enum RelativePathBase: String, Codable, Sendable, CaseIterable {
    case gitRoot, folder
}

public enum RelativePathFallback: String, Codable, Sendable, CaseIterable {
    case fullPath, tildePath, skip
}

public struct RelativePathSettings: Codable, Sendable, Equatable {
    public var base: RelativePathBase
    public var folder: String?
    public var fallback: RelativePathFallback

    public init(base: RelativePathBase = .gitRoot, folder: String? = nil, fallback: RelativePathFallback = .fullPath) {
        self.base = base
        self.folder = folder
        self.fallback = fallback
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let base = try container.decodeIfPresent(String.self, forKey: .base)
        self.base = base.flatMap(RelativePathBase.init(rawValue:)) ?? .gitRoot
        folder = try container.decodeIfPresent(String.self, forKey: .folder)
        let fallback = try container.decodeIfPresent(String.self, forKey: .fallback)
        self.fallback = fallback.flatMap(RelativePathFallback.init(rawValue:)) ?? .fullPath
    }
}

public struct CustomCopyFormat: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var template: String

    public init(id: String, name: String, template: String) {
        self.id = id
        self.name = name
        self.template = template
    }

    public var displayName: String { name.isEmpty ? localized("未命名格式") : name }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        template = try container.decodeIfPresent(String.self, forKey: .template) ?? ""
    }
}

public struct CopyPathSettings: Codable, Sendable, Equatable {
    public var defaultFormat: CopyFormat
    public var notice: CopyNoticeStyle
    public var relativePath: RelativePathSettings
    public var customFormats: [CustomCopyFormat]

    public init(
        defaultFormat: CopyFormat = .fullPath,
        notice: CopyNoticeStyle = .content,
        relativePath: RelativePathSettings = RelativePathSettings(),
        customFormats: [CustomCopyFormat] = []
    ) {
        var ids: Set<String> = []
        self.customFormats = customFormats.filter { !$0.id.isEmpty && ids.insert($0.id).inserted }
        if case .custom(let id) = defaultFormat, !ids.contains(id) {
            self.defaultFormat = .fullPath
        } else {
            self.defaultFormat = defaultFormat
        }
        self.notice = notice
        self.relativePath = relativePath
    }

    public func customFormat(id: String) -> CustomCopyFormat? {
        customFormats.first { $0.id == id }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawFormat = try container.decodeIfPresent(String.self, forKey: .defaultFormat)
        let rawNotice = try container.decodeIfPresent(String.self, forKey: .notice)
        self.init(
            defaultFormat: rawFormat.flatMap(CopyFormat.init(rawValue:)) ?? .fullPath,
            notice: rawNotice.flatMap(CopyNoticeStyle.init(rawValue:)) ?? .content,
            relativePath: try container.decodeIfPresent(RelativePathSettings.self, forKey: .relativePath) ?? RelativePathSettings(),
            customFormats: try container.decodeIfPresent([CustomCopyFormat].self, forKey: .customFormats) ?? []
        )
    }
}
