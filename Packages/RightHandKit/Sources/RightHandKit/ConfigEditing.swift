import Foundation

/// 跨菜单、复制格式和快捷键的关联修改。界面只负责保存返回的配置。
public enum ConfigEditing {
    public static func addingCustomFormat(to config: RightHandConfig, id: String) -> RightHandConfig {
        var result = config
        result.copyPath.customFormats.append(CustomCopyFormat(id: id, name: localized("新格式"), template: "{path}"))
        func adding(to items: [MenuItemConfig]) -> [MenuItemConfig] {
            items.map { original in
                var item = original
                if item.kind == .group(.copyPathAs) {
                    item.children.append(MenuItemConfig(kind: .action(.copyCustom(id))))
                }
                return item
            }
        }
        result.menu.items = adding(to: result.menu.items)
        result.menu.scenes = result.menu.scenes.mapValues { adding(to: $0) }
        return result
    }

    public static func deletingCustomFormat(_ id: String, from config: RightHandConfig) -> RightHandConfig {
        var result = config
        result.copyPath.customFormats.removeAll { $0.id == id }
        if result.copyPath.defaultFormat == .custom(id) { result.copyPath.defaultFormat = .fullPath }
        result.shortcuts.removeAll { $0.action == .copyCustom(id) }
        func removing(from items: [MenuItemConfig]) -> [MenuItemConfig] {
            items.compactMap { original in
                guard original.kind != .action(.copyCustom(id)) else { return nil }
                var item = original
                item.children = removing(from: item.children)
                return item
            }
        }
        result.menu.items = removing(from: result.menu.items)
        result.menu.scenes = result.menu.scenes.mapValues { removing(from: $0) }
        return result
    }

    public static func settingSeparateMenu(_ enabled: Bool, for scene: MenuScene, in config: RightHandConfig) -> RightHandConfig {
        var result = config
        if enabled {
            if result.menu.scenes[scene] == nil { result.menu.scenes[scene] = result.menu.items }
        } else {
            result.menu.scenes.removeValue(forKey: scene)
        }
        return result
    }

    public static func needsDiscardConfirmation(for scene: MenuScene, in config: RightHandConfig) -> Bool {
        guard let items = config.menu.scenes[scene] else { return false }
        return items != config.menu.items
    }

    public static func resettingMenu(for scene: MenuScene?, in config: RightHandConfig) -> RightHandConfig {
        var result = config
        let items = MenuConfig.defaultItems(copyPath: config.copyPath)
        if let scene { result.menu.scenes[scene] = items }
        else { result.menu.items = items }
        return result
    }

    public static func resettingSettings(in config: RightHandConfig) -> RightHandConfig {
        RightHandConfig(settingsWindow: config.settingsWindow)
    }
}

public extension MenuConfig {
    /// 恢复菜单时保留已有的自定义格式，并放在「复制路径为」末尾。
    static func defaultItems(copyPath: CopyPathSettings) -> [MenuItemConfig] {
        Self.default.items.map { original in
            var item = original
            if item.kind == .group(.copyPathAs) {
                item.children += copyPath.customFormats.map { MenuItemConfig(kind: .action(.copyCustom($0.id))) }
            }
            return item
        }
    }
}
