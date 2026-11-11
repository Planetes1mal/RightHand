import Foundation

/// 右手的全部配置。存成 JSON 放在 App Group 共享目录里，三个进程都能读。
///
/// 不用 `UserDefaults(suiteName:)`：沙盒里的访达扩展和不在沙盒里的设置 App
/// 读写的是两个不同位置的 plist，数据对不上。
public struct RightHandConfig: Codable, Sendable, Equatable {
    public var copyPath: CopyPathSettings
    public var menu: MenuConfig
    public var quickMenu: QuickMenuSettings
    public var openWith: OpenWithSettings
    public var transfer: TransferSettings
    public var settingsWindow: SettingsWindowSettings
    public var shortcuts: [FormatShortcut]
    /// 后台服务是否在菜单栏显示图标；隐藏后服务照常运行。
    public var showsMenuBarIcon: Bool
    /// 界面语言；三个进程读到配置时各自套用。
    public var language: AppLanguage

    public init(
        copyPath: CopyPathSettings = CopyPathSettings(),
        menu: MenuConfig = .default,
        quickMenu: QuickMenuSettings = QuickMenuSettings(),
        openWith: OpenWithSettings = OpenWithSettings(),
        transfer: TransferSettings = TransferSettings(),
        settingsWindow: SettingsWindowSettings = SettingsWindowSettings(),
        shortcuts: [FormatShortcut] = [],
        showsMenuBarIcon: Bool = true,
        language: AppLanguage = .system
    ) {
        self.copyPath = copyPath
        self.menu = menu
        self.quickMenu = quickMenu
        self.openWith = openWith
        self.transfer = transfer
        self.settingsWindow = settingsWindow
        self.showsMenuBarIcon = showsMenuBarIcon
        self.language = language
        self.shortcuts = FormatShortcut.normalized(shortcuts, copyPath: copyPath, quickMenu: quickMenu)
        removeMissingCustomFormats()
    }

    // 字段缺失时用默认值，这样旧版本写的配置文件也能读
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        copyPath = try container.decodeIfPresent(CopyPathSettings.self, forKey: .copyPath) ?? CopyPathSettings()
        menu = try container.decodeIfPresent(MenuConfig.self, forKey: .menu) ?? .default
        quickMenu = try container.decodeIfPresent(QuickMenuSettings.self, forKey: .quickMenu) ?? QuickMenuSettings()
        openWith = try container.decodeIfPresent(OpenWithSettings.self, forKey: .openWith) ?? OpenWithSettings()
        transfer = try container.decodeIfPresent(TransferSettings.self, forKey: .transfer) ?? TransferSettings()
        settingsWindow = try container.decodeIfPresent(SettingsWindowSettings.self, forKey: .settingsWindow) ?? SettingsWindowSettings()
        showsMenuBarIcon = try container.decodeIfPresent(Bool.self, forKey: .showsMenuBarIcon) ?? true
        // 不认识的语言按跟随系统处理，不让整份配置读取失败
        language = (try container.decodeIfPresent(String.self, forKey: .language)).flatMap(AppLanguage.init(rawValue:)) ?? .system
        let shortcuts = try container.decodeIfPresent([DecodedShortcut].self, forKey: .shortcuts)?.compactMap(\.value) ?? []
        self.shortcuts = FormatShortcut.normalized(shortcuts, copyPath: copyPath, quickMenu: quickMenu)
        removeMissingCustomFormats()
        if !container.contains(.transfer) { menu = menu.addingFileTransfers() }
    }

    private mutating func removeMissingCustomFormats() {
        let ids = Set(copyPath.customFormats.map(\.id))
        func cleaned(_ items: [MenuItemConfig]) -> [MenuItemConfig] {
            items.compactMap { original in
                var item = original
                if case .action(.copyCustom(let id)) = item.kind, !ids.contains(id) { return nil }
                item.children = cleaned(item.children)
                return item
            }
        }
        menu.items = cleaned(menu.items)
        menu.scenes = menu.scenes.mapValues(cleaned)
    }
}

/// 设置窗口退出后仍需保留的页面标识；页面的界面定义留在设置 App 中。
public struct SettingsWindowSettings: Codable, Sendable, Equatable {
    public var lastPage: String

    public init(lastPage: String = "menu") {
        self.lastPage = lastPage
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastPage = try container.decodeIfPresent(String.self, forKey: .lastPage) ?? "menu"
    }
}

/// 用哪个 App 打开。名称保存在配置里，扩展无需查找 App 就能生成标题。
public struct AppChoice: Codable, Sendable, Hashable {
    public var bundleID: String
    public var name: String

    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }

    /// 内置的默认终端按界面语言显示；用户自己选的 App 名称是数据，原样显示。
    public var displayName: String {
        self == OpenWithSettings.defaultTerminal ? localized("终端") : name
    }
}

public struct OpenWithSettings: Codable, Sendable, Equatable {
    public static let defaultTerminal = AppChoice(bundleID: "com.apple.Terminal", name: "终端")
    public static let defaultEditor = AppChoice(bundleID: "com.microsoft.VSCode", name: "VS Code")

    public var terminal: AppChoice
    public var editor: AppChoice

    public init(terminal: AppChoice = Self.defaultTerminal, editor: AppChoice = Self.defaultEditor) {
        self.terminal = terminal
        self.editor = editor
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let terminal = try container.decodeIfPresent(AppChoice.self, forKey: .terminal)
        let editor = try container.decodeIfPresent(AppChoice.self, forKey: .editor)
        self.terminal = Self.validChoice(terminal) ?? Self.defaultTerminal
        self.editor = Self.validChoice(editor) ?? Self.defaultEditor
    }

    private static func validChoice(_ choice: AppChoice?) -> AppChoice? {
        guard let choice, !choice.bundleID.isEmpty, !choice.name.isEmpty else { return nil }
        return choice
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
        case .noContainer: localized("找不到 App Group 共享目录，检查签名和 App Group 权限")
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
