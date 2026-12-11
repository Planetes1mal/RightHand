import Foundation

public enum FinderViewMode: String, CaseIterable, Codable, Sendable {
    case keep, icon, list, column, gallery

    public var title: String {
        switch self {
        case .keep: localized("保留当前视图")
        case .icon: localized("图标")
        case .list: localized("列表")
        case .column: localized("分栏")
        case .gallery: localized("画廊")
        }
    }
}

public enum FinderSortOrder: String, CaseIterable, Codable, Sendable {
    case keep, none, snapToGrid, name, kind, lastOpened, dateAdded, dateModified, dateCreated, size, tags

    public var title: String {
        switch self {
        case .keep: localized("保留当前排序")
        case .none: localized("无排序（图标视图）")
        case .snapToGrid: localized("吸附到网格（图标视图）")
        case .name: localized("名称")
        case .kind: localized("种类")
        case .lastOpened: localized("上次打开日期")
        case .dateAdded: localized("添加日期")
        case .dateModified: localized("修改日期")
        case .dateCreated: localized("创建日期")
        case .size: localized("大小")
        case .tags: localized("标签")
        }
    }
}

public enum FinderGroupOrder: String, CaseIterable, Codable, Sendable {
    case keep, none, name, kind, application, lastOpened, dateAdded, dateModified, dateCreated, size, tags

    public var title: String {
        switch self {
        case .keep: localized("保留当前分组")
        case .none: localized("无分组")
        case .application: localized("应用程序")
        case .name: FinderSortOrder.name.title
        case .kind: FinderSortOrder.kind.title
        case .lastOpened: FinderSortOrder.lastOpened.title
        case .dateAdded: FinderSortOrder.dateAdded.title
        case .dateModified: FinderSortOrder.dateModified.title
        case .dateCreated: FinderSortOrder.dateCreated.title
        case .size: FinderSortOrder.size.title
        case .tags: FinderSortOrder.tags.title
        }
    }
}

public struct FinderViewRule: Codable, Sendable, Equatable {
    public var view: FinderViewMode
    public var group: FinderGroupOrder
    public var sort: FinderSortOrder

    public init(view: FinderViewMode = .keep, group: FinderGroupOrder = .keep, sort: FinderSortOrder = .keep) {
        self.view = view
        self.group = group
        self.sort = sort
    }
}

public struct FinderFolderOverride: Codable, Sendable, Equatable, Identifiable {
    public var id: String { path }
    public var path: String
    public var rule: FinderViewRule
    public var includesSubfolders: Bool

    public init(path: String, rule: FinderViewRule, includesSubfolders: Bool = true) {
        self.path = URL(fileURLWithPath: path).standardizedFileURL.path
        self.rule = rule
        self.includesSubfolders = includesSubfolders
    }
}

public struct FinderWindowFrame: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct FinderEnhancementSettings: Codable, Sendable, Equatable {
    public var viewEnabled = false
    public var defaultRule = FinderViewRule(group: .name, sort: .kind)
    private var presets: [LegacyPreset]?
    private var selectedPresetID: String?
    public var overrides: [FinderFolderOverride] = []
    public var quickGoEnabled = false
    public var reopenEnabled = false
    public var windowLayoutEnabled = false
    public var windowFrame: FinderWindowFrame?
    public var cutPasteEnabled = false

    public var needsFolderPath: Bool { viewEnabled || quickGoEnabled || reopenEnabled }

    public init() {}

    public init(from decoder: any Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        viewEnabled = try values.decodeIfPresent(Bool.self, forKey: .viewEnabled) ?? false
        presets = try values.decodeIfPresent([LegacyPreset].self, forKey: .presets)
        selectedPresetID = try values.decodeIfPresent(String.self, forKey: .selectedPresetID)
        let legacyPresets = presets ?? []
        let priorDefault = legacyPresets.first { $0.id == selectedPresetID } ?? legacyPresets.first
        defaultRule = try values.decodeIfPresent(FinderViewRule.self, forKey: .defaultRule)
            ?? priorDefault?.rule ?? defaultRule
        let folders = try values.decodeIfPresent([StoredFolder].self, forKey: .overrides) ?? []
        overrides = folders.map { folder in
            let rule = folder.rule ?? legacyPresets.first { $0.id == folder.presetID }?.rule ?? defaultRule
            return FinderFolderOverride(path: folder.path, rule: rule, includesSubfolders: folder.includesSubfolders)
        }
        quickGoEnabled = try values.decodeIfPresent(Bool.self, forKey: .quickGoEnabled) ?? false
        reopenEnabled = try values.decodeIfPresent(Bool.self, forKey: .reopenEnabled) ?? false
        windowLayoutEnabled = try values.decodeIfPresent(Bool.self, forKey: .windowLayoutEnabled) ?? false
        windowFrame = try values.decodeIfPresent(FinderWindowFrame.self, forKey: .windowFrame)
        cutPasteEnabled = try values.decodeIfPresent(Bool.self, forKey: .cutPasteEnabled) ?? false
    }

    public func viewRule(for url: URL) -> FinderViewRule? {
        guard viewEnabled, url.isFileURL else { return nil }
        let path = url.standardizedFileURL.path
        let match = overrides.filter { entry in
            path == entry.path || (entry.includesSubfolders && path.hasPrefix(entry.path == "/" ? "/" : entry.path + "/"))
        }.max { $0.path.count < $1.path.count }
        return match?.rule ?? defaultRule
    }

    private struct LegacyPreset: Codable, Equatable {
        let id: String
        let name: String
        let rule: FinderViewRule
    }

    private struct StoredFolder: Decodable {
        let path: String
        let includesSubfolders: Bool
        let rule: FinderViewRule?
        let presetID: String?
    }
}
