import Foundation

/// 用户固定的归档目标；最近使用记录独立存储，避免后台操作覆盖设置。
public struct TransferSettings: Codable, Sendable, Equatable {
    public var favorites: [String]

    public init(favorites: [String] = []) {
        self.favorites = TransferPath.normalized(favorites)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(favorites: try container.decodeIfPresent([String].self, forKey: .favorites) ?? [])
    }
}

public extension TransferSettings {
    /// 把一个常用目录移到新位置。位置按移走它之后的列表计算，超出范围时放到两端。
    mutating func moveFavorite(_ path: String, to index: Int) {
        guard let current = favorites.firstIndex(of: path) else { return }
        favorites.remove(at: current)
        favorites.insert(path, at: min(max(index, 0), favorites.count))
    }
}

public struct TransferHistory: Codable, Sendable, Equatable {
    public static let limit = 8
    public var destinations: [String]

    public init(destinations: [String] = []) {
        self.destinations = Array(TransferPath.normalized(destinations).prefix(Self.limit))
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(destinations: try container.decodeIfPresent([String].self, forKey: .destinations) ?? [])
    }

    public mutating func record(_ path: String) {
        guard let path = TransferPath.normalized([path]).first else { return }
        self = Self(destinations: [path] + destinations)
    }
}

/// 只做路径的词法标准化，保留用户选择的符号链接和暂时离线的卷宗。
private enum TransferPath {
    static func normalized(_ paths: [String]) -> [String] {
        var seen: Set<String> = []
        return paths.compactMap { path in
            guard path.hasPrefix("/"), !path.contains("\0") else { return nil }
            let path = URL(filePath: path).standardizedFileURL.path
            return seen.insert(path).inserted ? path : nil
        }
    }
}

public enum TransferHistoryStore {
    private static let lock = NSLock()

    public static var fileURL: URL? {
        ConfigStore.fileURL?.deletingLastPathComponent().appending(path: "transfer-history.json")
    }

    public static func load() -> TransferHistory {
        fileURL.map(load(from:)) ?? TransferHistory()
    }

    public static func record(_ path: String) throws {
        guard let fileURL else { throw ConfigStoreError.noContainer }
        try record(path, to: fileURL)
    }

    public static func clear() throws {
        guard let fileURL else { throw ConfigStoreError.noContainer }
        try clear(at: fileURL)
    }

    static func clear(at url: URL) throws {
        try lock.withLock {
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            try FileManager.default.removeItem(at: url)
        }
    }

    static func load(from url: URL) -> TransferHistory {
        guard let data = try? Data(contentsOf: url),
              let history = try? JSONDecoder().decode(TransferHistory.self, from: data)
        else { return TransferHistory() }
        return history
    }

    static func record(_ path: String, to url: URL) throws {
        try lock.withLock {
            var history = load(from: url)
            history.record(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(history).write(to: url, options: .atomic)
        }
    }
}
