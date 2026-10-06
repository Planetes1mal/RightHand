import Foundation

/// 右手的全部配置。存成 JSON 放在 App Group 共享目录里，三个进程都能读。
///
/// 不用 `UserDefaults(suiteName:)`：沙盒里的访达扩展和不在沙盒里的设置 App
/// 读写的是两个不同位置的 plist，数据对不上。
public struct RightHandConfig: Codable, Sendable, Equatable {
    public var copyPath: CopyPathSettings
    public var menu: MenuConfig
    public var quickMenu: QuickMenuSettings

    public init(
        copyPath: CopyPathSettings = CopyPathSettings(),
        menu: MenuConfig = .default,
        quickMenu: QuickMenuSettings = QuickMenuSettings()
    ) {
        self.copyPath = copyPath
        self.menu = menu
        self.quickMenu = quickMenu
    }

    // 字段缺失时用默认值，这样旧版本写的配置文件也能读
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        copyPath = try container.decodeIfPresent(CopyPathSettings.self, forKey: .copyPath) ?? CopyPathSettings()
        menu = try container.decodeIfPresent(MenuConfig.self, forKey: .menu) ?? .default
        quickMenu = try container.decodeIfPresent(QuickMenuSettings.self, forKey: .quickMenu) ?? QuickMenuSettings()
    }
}

/// 快捷键菜单的设置。
public struct QuickMenuSettings: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var hotKey: HotKey

    public init(enabled: Bool = true, hotKey: HotKey = .quickMenuDefault) {
        self.enabled = enabled
        self.hotKey = hotKey
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        hotKey = try container.decodeIfPresent(HotKey.self, forKey: .hotKey) ?? .quickMenuDefault
    }
}

public enum ConfigStoreError: LocalizedError {
    case noContainer

    public var errorDescription: String? {
        switch self {
        case .noContainer: "找不到 App Group 共享目录，检查签名和 App Group 权限"
        }
    }
}

/// 读写配置文件：`~/Library/Group Containers/<App Group>/config.json`。
public enum ConfigStore {
    public static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedConstants.appGroupID)?
            .appending(path: "config.json")
    }

    /// 读取配置。文件不存在或格式不对时返回默认配置。
    public static func load() -> RightHandConfig {
        guard let fileURL else { return RightHandConfig() }
        return load(from: fileURL)
    }

    public static func save(_ config: RightHandConfig) throws {
        guard let fileURL else { throw ConfigStoreError.noContainer }
        try save(config, to: fileURL)
    }

    static func load(from url: URL) -> RightHandConfig {
        guard let data = try? Data(contentsOf: url),
              let config = try? JSONDecoder().decode(RightHandConfig.self, from: data)
        else { return RightHandConfig() }
        return config
    }

    static func save(_ config: RightHandConfig, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }
}

public struct CopyPathSettings: Codable, Sendable, Equatable {
    public var defaultFormat: PathFormat

    public init(defaultFormat: PathFormat = .fullPath) {
        self.defaultFormat = defaultFormat
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawValue = try container.decodeIfPresent(String.self, forKey: .defaultFormat)
        defaultFormat = rawValue.flatMap(PathFormat.init(rawValue:)) ?? .fullPath
    }
}

public enum MenuGroup: String, Codable, Sendable, CaseIterable {
    case copyPathAs, new, more
}

public struct MenuConfig: Codable, Sendable, Equatable {
    public var items: [MenuItemConfig]

    public init(items: [MenuItemConfig]) {
        self.items = items
    }

    public static let `default` = MenuConfig(items: [
        MenuItemConfig(kind: .action(.copyPath)),
        MenuItemConfig(kind: .group(.copyPathAs)),
        MenuItemConfig(kind: .action(.openInTerminal)),
        MenuItemConfig(kind: .action(.openInEditor)),
        MenuItemConfig(kind: .group(.new)),
        MenuItemConfig(kind: .group(.more)),
    ])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decodeIfPresent([FailableDecodable<MenuItemConfig>].self, forKey: .items)?
            .compactMap(\.value) ?? Self.default.items
    }
}

public struct MenuItemConfig: Codable, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case action(MenuAction)
        case group(MenuGroup)
        case separator
    }

    public var kind: Kind
    public var enabled: Bool

    public init(kind: Kind, enabled: Bool = true) {
        self.kind = kind
        self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey {
        case action, group, separator, enabled
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        if let id = try container.decodeIfPresent(String.self, forKey: .action), let action = MenuAction(id: id) {
            kind = .action(action)
        } else if let group = try container.decodeIfPresent(MenuGroup.self, forKey: .group) {
            kind = .group(group)
        } else if try container.decodeIfPresent(Bool.self, forKey: .separator) == true {
            kind = .separator
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "不认识的菜单项"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch kind {
        case .action(let action): try container.encode(action.id, forKey: .action)
        case .group(let group): try container.encode(group, forKey: .group)
        case .separator: try container.encode(true, forKey: .separator)
        }
        if !enabled { try container.encode(false, forKey: .enabled) }
    }
}

/// 新版本写入的未知菜单项只影响该项，不影响整份配置。
private struct FailableDecodable<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}
