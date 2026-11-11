import Foundation

public enum MenuGroup: String, Codable, Sendable, CaseIterable {
    case copyPathAs, new, more
}

public struct MenuConfig: Codable, Sendable, Equatable {
    public var items: [MenuItemConfig]
    public var scenes: [MenuScene: [MenuItemConfig]]

    public init(items: [MenuItemConfig], scenes: [MenuScene: [MenuItemConfig]] = [:]) {
        self.items = Self.normalized(items)
        self.scenes = scenes.mapValues(Self.normalized)
    }

    public func items(for scene: MenuScene) -> [MenuItemConfig] {
        scenes[scene] ?? items
    }

    public static let `default` = MenuConfig(items: [
        MenuItemConfig(kind: .action(.copyPath)),
        MenuItemConfig(kind: .group(.copyPathAs)),
        MenuItemConfig(kind: .action(.openInTerminal)),
        MenuItemConfig(kind: .action(.openInEditor)),
        MenuItemConfig(kind: .group(.new)),
        MenuItemConfig(kind: .action(.transfer(.move))),
        MenuItemConfig(kind: .action(.transfer(.copy))),
        MenuItemConfig(kind: .group(.more)),
    ])

    /// 旧配置首次升级时只补入归档动作，保留用户的分组、顺序和开关。
    public func addingFileTransfers() -> MenuConfig {
        func adding(to original: [MenuItemConfig]) -> [MenuItemConfig] {
            guard !original.isEmpty else { return original }
            let existing = Set(original.flatMap { item -> [MenuAction] in
                if case .action(let action) = item.kind { return [action] }
                return item.children.compactMap { if case .action(let action) = $0.kind { action } else { nil } }
            })
            let additions = TransferOperation.allCases.map(MenuAction.transfer)
                .filter { !existing.contains($0) }.map { MenuItemConfig(kind: .action($0)) }
            var items = original
            let insertion = items.firstIndex { $0.kind == .group(.more) } ?? items.endIndex
            items.insert(contentsOf: additions, at: insertion)
            return items
        }
        var updated = self
        updated.items = adding(to: items)
        for (scene, items) in scenes where scene != .container {
            updated.scenes[scene] = adding(to: items)
        }
        return updated
    }

    private enum CodingKeys: String, CodingKey { case items, scenes }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let items = try container.decodeIfPresent([FailableDecodable<MenuItemConfig>].self, forKey: .items)?
            .compactMap(\.value) ?? Self.default.items
        let rawScenes = try container.decodeIfPresent(
            [String: FailableDecodable<[FailableDecodable<MenuItemConfig>]>].self,
            forKey: .scenes
        ) ?? [:]
        var scenes: [MenuScene: [MenuItemConfig]] = [:]
        for (rawValue, value) in rawScenes {
            guard let scene = MenuScene(rawValue: rawValue), let entries = value.value else { continue }
            scenes[scene] = entries.compactMap(\.value)
        }
        self.init(items: items, scenes: scenes)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(items, forKey: .items)
        if !scenes.isEmpty {
            let rawScenes = Dictionary(uniqueKeysWithValues: scenes.map { ($0.key.rawValue, $0.value) })
            try container.encode(rawScenes, forKey: .scenes)
        }
    }

    /// 每份菜单独立整理，动作按一级项及其子项的出现顺序保留第一次。
    private static func normalized(_ items: [MenuItemConfig]) -> [MenuItemConfig] {
        var actions: Set<MenuAction> = []
        var groups: Set<MenuGroup> = []
        var customIDs: Set<String> = []

        func keepActionOrSeparator(_ item: MenuItemConfig) -> MenuItemConfig? {
            switch item.kind {
            case .action(let action): return actions.insert(action).inserted ? item : nil
            case .separator: return item
            case .group, .customGroup: return nil
            }
        }

        return items.compactMap { original in
            var item = original
            switch item.kind {
            case .action, .separator:
                return keepActionOrSeparator(item)
            case .group(let group):
                guard groups.insert(group).inserted else { return nil }
            case .customGroup(let id):
                if id.isEmpty || customIDs.contains(id) {
                    var replacement = UUID().uuidString
                    while customIDs.contains(replacement) { replacement = UUID().uuidString }
                    item.kind = .customGroup(id: replacement)
                    customIDs.insert(replacement)
                } else {
                    customIDs.insert(id)
                }
            }
            item.children = item.children.compactMap(keepActionOrSeparator)
            return item
        }
    }
}

public struct MenuItemConfig: Codable, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case action(MenuAction)
        case group(MenuGroup)
        case customGroup(id: String)
        case separator
    }

    public var kind: Kind
    public var enabled: Bool
    public var title: String?
    public var symbol: String?
    public var children: [MenuItemConfig]

    public init(
        kind: Kind,
        enabled: Bool = true,
        title: String? = nil,
        symbol: String? = nil,
        children: [MenuItemConfig]? = nil
    ) {
        self.kind = kind
        self.title = title.flatMap { $0.isEmpty ? nil : $0 }
        self.symbol = symbol
        switch kind {
        case .action:
            self.enabled = enabled
            self.children = []
        case .group(let group):
            self.enabled = true
            // 第二轮的分组没有 items；停用的分组迁移成所有默认动作停用。
            self.children = children ?? group.actions.map { MenuItemConfig(kind: .action($0), enabled: enabled) }
            self.children.removeAll { $0.isGroup }
        case .customGroup:
            self.enabled = true
            self.children = (children ?? []).filter { !$0.isGroup }
        case .separator:
            self.enabled = true
            self.title = nil
            self.symbol = nil
            self.children = []
        }
    }

    public var isGroup: Bool { groupID != nil }

    public var groupID: String? {
        switch kind {
        case .group(let group): group.rawValue
        case .customGroup(let id): id
        case .action, .separator: nil
        }
    }

    public func defaultTitle(using config: RightHandConfig, parentGroup: MenuGroup? = nil) -> String {
        switch kind {
        case .action(let action):
            parentGroup != nil && action.defaultGroup == parentGroup
                ? action.title(using: config) : action.fullTitle(using: config)
        case .group(let group): group.title
        case .customGroup: localized("未命名分组")
        case .separator: localized("分隔线")
        }
    }

    public func title(using config: RightHandConfig, parentGroup: MenuGroup? = nil) -> String {
        if let title, !title.isEmpty { return title }
        return defaultTitle(using: config, parentGroup: parentGroup)
    }

    public var resolvedSymbol: String {
        if let symbol { return symbol }
        switch kind {
        case .action(let action): return action.symbol
        case .group(let group): return group.symbol
        case .customGroup: return "folder"
        case .separator: return ""
        }
    }

    private enum CodingKeys: String, CodingKey {
        case action, group, customGroup, separator, enabled, title, symbol, items
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind: Kind
        if let id = try container.decodeIfPresent(String.self, forKey: .action), let action = MenuAction(id: id) {
            kind = .action(action)
        } else if let group = try container.decodeIfPresent(MenuGroup.self, forKey: .group) {
            kind = .group(group)
        } else if let id = try container.decodeIfPresent(String.self, forKey: .customGroup) {
            kind = .customGroup(id: id)
        } else if try container.decodeIfPresent(Bool.self, forKey: .separator) == true {
            kind = .separator
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "不认识的菜单项"))
        }
        let children = try container.decodeIfPresent([FailableDecodable<MenuItemConfig>].self, forKey: .items)?
            .compactMap(\.value)
        self.init(
            kind: kind,
            enabled: try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true,
            title: try container.decodeIfPresent(String.self, forKey: .title),
            symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
            children: children
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch kind {
        case .action(let action):
            try container.encode(action.id, forKey: .action)
            if !enabled { try container.encode(false, forKey: .enabled) }
        case .group(let group):
            try container.encode(group, forKey: .group)
            try container.encode(children, forKey: .items)
        case .customGroup(let id):
            try container.encode(id, forKey: .customGroup)
            try container.encode(children, forKey: .items)
        case .separator:
            try container.encode(true, forKey: .separator)
        }
        if let title, !title.isEmpty { try container.encode(title, forKey: .title) }
        try container.encodeIfPresent(symbol, forKey: .symbol)
    }
}

/// 不认识的项只影响该项，不影响其余菜单内容。
private struct FailableDecodable<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) throws {
        value = try? Value(from: decoder)
    }
}
