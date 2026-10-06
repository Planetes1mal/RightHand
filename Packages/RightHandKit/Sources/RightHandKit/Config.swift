import Foundation

/// 右手的全部配置。存成 JSON 放在 App Group 共享目录里，三个进程都能读。
///
/// 不用 `UserDefaults(suiteName:)`：沙盒里的访达扩展和不在沙盒里的设置 App
/// 读写的是两个不同位置的 plist，数据对不上。
public struct RightHandConfig: Codable, Sendable, Equatable {
    public var quickMenu: QuickMenuSettings

    public init(quickMenu: QuickMenuSettings = QuickMenuSettings()) {
        self.quickMenu = quickMenu
    }

    // 字段缺失时用默认值，这样旧版本写的配置文件也能读
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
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
