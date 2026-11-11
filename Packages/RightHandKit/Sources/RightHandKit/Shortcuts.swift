import Foundation

/// 复制格式的快捷键；停用时仍保留组合并参与冲突检查。
public struct FormatShortcut: Codable, Sendable, Equatable {
    public var action: MenuAction
    public var hotKey: HotKey
    public var enabled: Bool

    public init(action: MenuAction, hotKey: HotKey, enabled: Bool = true) {
        self.action = action
        self.hotKey = hotKey
        self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey { case action, hotKey, enabled }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .action)
        guard let action = MenuAction(id: id) else {
            throw DecodingError.dataCorruptedError(forKey: .action, in: container, debugDescription: "不认识的快捷键动作")
        }
        self.action = action
        hotKey = try container.decode(HotKey.self, forKey: .hotKey)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(action.id, forKey: .action)
        try container.encode(hotKey, forKey: .hotKey)
        if !enabled { try container.encode(false, forKey: .enabled) }
    }

    /// 读取时保留第一次出现的有效动作和组合，顺序就是添加顺序。
    static func normalized(_ shortcuts: [Self], copyPath: CopyPathSettings, quickMenu: QuickMenuSettings) -> [Self] {
        var actions: Set<MenuAction> = []
        var combinations = [quickMenu.hotKey]
        return shortcuts.filter { shortcut in
            guard let format = shortcut.action.copyFormat, shortcut.hotKey.isValid else { return false }
            if case .custom(let id) = format, copyPath.customFormat(id: id) == nil { return false }
            guard !actions.contains(shortcut.action),
                  !combinations.contains(where: { $0.hasSameCombination(as: shortcut.hotKey) }) else { return false }
            actions.insert(shortcut.action)
            combinations.append(shortcut.hotKey)
            return true
        }
    }
}

public extension MenuAction {
    /// 一级「复制路径」不算可独立绑定快捷键的格式。
    var copyFormat: CopyFormat? {
        switch self {
        case .copyPathAs(let format): .builtIn(format)
        case .copyCustom(let id): .custom(id)
        default: nil
        }
    }
}

public extension CopyFormat {
    var action: MenuAction {
        switch self {
        case .builtIn(let format): .copyPathAs(format)
        case .custom(let id): .copyCustom(id)
        }
    }
}

public extension HotKey {
    /// 标签只用于显示，不能让同一键码因为标签不同而重复登记。
    func hasSameCombination(as other: HotKey) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }
}

public enum ShortcutValidation {
    /// recording 为 nil 时正在录制「呼出右手菜单」。
    public static func message(for candidate: HotKey, recording: MenuAction?, config: RightHandConfig) -> String? {
        guard !candidate.modifiers.isDisjoint(with: [.control, .option]) else {
            return localized("需要包含 ⌃ 或 ⌥。")
        }
        if recording != nil, candidate.hasSameCombination(as: config.quickMenu.hotKey) {
            return localized("\(candidate.displayString) 已经用来呼出右手菜单了，请换一个。")
        }
        if let other = config.shortcuts.first(where: {
            $0.action != recording && candidate.hasSameCombination(as: $0.hotKey)
        }) {
            return localized("\(candidate.displayString) 已经给「\(other.action.fullTitle(using: config))」用了，请换一个。")
        }
        return nil
    }
}

/// 未知或不完整的快捷键只丢掉这一项，不影响其他设置。
struct DecodedShortcut: Decodable {
    let value: FormatShortcut?
    init(from decoder: any Decoder) throws { value = try? FormatShortcut(from: decoder) }
}
