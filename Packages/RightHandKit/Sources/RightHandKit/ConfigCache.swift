import Foundation
import OSLog

/// 按修改时间缓存配置；所有可变状态都由同一把锁保护。
public final class ConfigCache: @unchecked Sendable {
    private let url: URL?
    private let lock = NSLock()
    private let logger: Logger
    private var config = RightHandConfig()
    private var modificationDate: Date?
    private var hasLoaded = false

    public init(url: URL? = ConfigStore.fileURL, logger: Logger = Logger()) {
        self.url = url
        self.logger = logger
    }

    public func current() -> RightHandConfig {
        lock.withLock { read(force: false) }
    }

    /// 收到 agent.reloadConfig 时，即使修改时间未变也重新读取。
    @discardableResult
    public func reload() -> RightHandConfig {
        lock.withLock { read(force: true) }
    }

    private func read(force: Bool) -> RightHandConfig {
        // URL 会缓存 resourceValues；每次从文件系统读取时间，才能识别外部修改和删除。
        let date = url.flatMap {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date
        }
        guard force || !hasLoaded || date != modificationDate else { return config }
        config = url.map(ConfigStore.load(from:)) ?? RightHandConfig()
        modificationDate = date
        hasLoaded = true
        // 后台服务和访达扩展都经过这里读配置，语言在这里套用，不用另外接线。
        Localization.language = config.language
        logger.info("已重新读取配置，一级菜单配置共 \(self.config.menu.items.count) 项")
        return config
    }
}
