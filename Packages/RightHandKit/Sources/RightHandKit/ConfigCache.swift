import Foundation
import OSLog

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

    @discardableResult
    public func reload() -> RightHandConfig {
        lock.withLock { read(force: true) }
    }

    private func read(force: Bool) -> RightHandConfig {
        let date = url.flatMap {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date
        }
        guard force || !hasLoaded || date != modificationDate else { return config }
        config = url.map(ConfigStore.load(from:)) ?? RightHandConfig()
        modificationDate = date
        hasLoaded = true
        Localization.language = config.language
        logger.info("已重新读取配置，一级菜单配置共 \(self.config.menu.items.count) 项")
        return config
    }
}
