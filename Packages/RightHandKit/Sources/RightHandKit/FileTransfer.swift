import Foundation

public enum TransferOperation: String, Codable, Sendable, CaseIterable {
    case move, copy

    /// 只用在日志里；界面上的句子按操作各写一条，不拿动词去拼。
    public var verb: String { self == .move ? "移动" : "复制" }
    public var title: String { self == .move ? localized("移动到…") : localized("复制到…") }
}

public enum TransferConflictResolution: Sendable {
    case skip, keepBoth, replace, cancel
}

public struct TransferConflict: Sendable {
    public let source: URL
    public let destination: URL

    public init(source: URL, destination: URL) {
        self.source = source
        self.destination = destination
    }
}

public struct TransferFailure: Sendable, Equatable {
    public let source: URL
    public let message: String

    public init(source: URL, message: String) {
        self.source = source
        self.message = message
    }
}

/// 一次移动的来去位置，用来撤销。
public struct TransferredItem: Sendable, Equatable {
    public let source: URL
    public let target: URL

    public init(source: URL, target: URL) {
        self.source = source
        self.target = target
    }
}

public struct TransferResult: Sendable {
    public let operation: TransferOperation
    public let destination: URL
    /// 实际完成的目标项目；保留两份时包含生成的新名称。
    public var completed: [URL]
    /// 跳过的源项目，包括已经随选中的父文件夹一起处理的子项目。
    public var skipped: [URL]
    public var failures: [TransferFailure]
    /// 传输已完成，但仍需处理的事项，例如清理不了的旧目标备份。
    public var warnings: [String]
    public var cancelled: Bool
    /// 移动成功的项目和它们原来的位置；复制不记录。
    public var moved: [TransferredItem] = []

    public init(
        operation: TransferOperation, destination: URL,
        completed: [URL] = [], skipped: [URL] = [],
        failures: [TransferFailure] = [], warnings: [String] = [], cancelled: Bool = false
    ) {
        self.operation = operation
        self.destination = destination
        self.completed = completed
        self.skipped = skipped
        self.failures = failures
        self.warnings = warnings
        self.cancelled = cancelled
    }
}

/// 文件操作在调用方的后台任务中执行；遇到同名项目时才异步请求用户选择。
public enum FileTransferEngine {
    public static func run(
        sources: [URL], to destination: URL, operation: TransferOperation,
        resolveConflict: @escaping @Sendable (TransferConflict) async -> TransferConflictResolution
    ) async -> TransferResult {
        let manager = FileManager()
        let destination = destination.standardizedFileURL
        var result = TransferResult(operation: operation, destination: destination)
        let sources = uniqueSources(sources)

        do {
            guard destination.isFileURL,
                  try manager.attributesOfItem(atPath: destination.resolvingSymlinksInPath().path)[.type] as? FileAttributeType == .typeDirectory else {
                throw TransferError(localized("目标不是可用的文件夹"))
            }
        } catch {
            result.failures = sources.map { TransferFailure(source: $0, message: localized("目标文件夹不可用：\(error.localizedDescription)")) }
            return result
        }

        // Finder 的搜索结果可同时选中父文件夹和其中的项目，父文件夹已经包含这些子项目。
        let selectedDirectories = sources.filter {
            (try? manager.attributesOfItem(atPath: $0.path)[.type] as? FileAttributeType) == .typeDirectory
        }.map(entryLocation)

        for source in sources {
            if Task.isCancelled {
                result.cancelled = true
                break
            }
            if selectedDirectories.contains(where: { isDescendant(entryLocation(source), of: $0) }) {
                result.skipped.append(source)
                continue
            }

            do {
                guard source.isFileURL else { throw TransferError(localized("源项目不是本地文件")) }
                let attributes = try manager.attributesOfItem(atPath: source.path)
                let isDirectory = attributes[.type] as? FileAttributeType == .typeDirectory
                let sourceLocation = entryLocation(source)
                let directoryLocation = destination.resolvingSymlinksInPath().standardizedFileURL
                var target = destination.appendingPathComponent(source.lastPathComponent)

                guard entryLocation(target) != sourceLocation else {
                    throw TransferError(localized("项目已经位于这个文件夹中"))
                }
                if isDirectory && (directoryLocation.path == sourceLocation.path || isDescendant(directoryLocation, of: sourceLocation)) {
                    throw TransferError(localized("不能把文件夹放入它自身或它的子文件夹"))
                }

                var replace = false
                if try itemExists(target, manager: manager) {
                    switch await resolveConflict(TransferConflict(source: source, destination: target)) {
                    case .skip:
                        result.skipped.append(source)
                        continue
                    case .cancel:
                        result.cancelled = true
                        return result
                    case .keepBoth:
                        let isPackage = try isDirectory && (source.resourceValues(forKeys: [.isPackageKey]).isPackage == true)
                        target = try availableName(for: target, preservesExtension: !isDirectory || isPackage, manager: manager)
                    case .replace:
                        // 替换祖先目录会连源项目一起移走，必须在任何文件变更之前拦截。
                        if isDescendant(sourceLocation, of: entryLocation(target)) {
                            throw TransferError(localized("目标文件夹包含源项目，不能替换它"))
                        }
                        replace = true
                    }
                }
                if Task.isCancelled {
                    result.cancelled = true
                    break
                }

                let cleanupWarning = try transfer(source, to: target, operation: operation, replace: replace, manager: manager)
                result.completed.append(target)
                if operation == .move { result.moved.append(TransferredItem(source: source, target: target)) }
                if let cleanupWarning {
                    result.warnings.append(cleanupWarning)
                }
            } catch {
                result.failures.append(TransferFailure(source: source, message: error.localizedDescription))
            }
        }
        return result
    }

    /// 把移动过的项目放回原处。原位置已被占用、原文件夹不在了或项目已不在目标处时，这一项保持不动并报告原因。
    public static func undoMove(_ items: [TransferredItem]) -> (restored: [URL], failures: [TransferFailure]) {
        let manager = FileManager()
        var restored: [URL] = []
        var failures: [TransferFailure] = []
        for item in items.reversed() {
            do {
                guard try itemExists(item.target, manager: manager) else {
                    throw TransferError(localized("项目已经不在目标文件夹里"))
                }
                if try itemExists(item.source, manager: manager) {
                    throw TransferError(localized("原位置已经有同名项目"))
                }
                guard try itemExists(item.source.deletingLastPathComponent(), manager: manager) else {
                    throw TransferError(localized("原来的文件夹已经不在了"))
                }
                try manager.moveItem(at: item.target, to: item.source)
                restored.append(item.source)
            } catch {
                failures.append(TransferFailure(source: item.target, message: error.localizedDescription))
            }
        }
        return (restored, failures)
    }

    /// 先准备新项目，再备份旧目标，最后发布新项目。失败时恢复源及旧目标。
    /// 同盘移动只重命名目录项；跨盘移动由 FileManager 执行复制后移除源项目。
    private static func transfer(
        _ source: URL, to target: URL, operation: TransferOperation, replace: Bool, manager: FileManager
    ) throws -> String? {
        let staging = target.deletingLastPathComponent().appendingPathComponent(".righthand-transfer-\(UUID().uuidString)")
        let incoming = staging.appendingPathComponent("incoming")
        let previous = staging.appendingPathComponent("previous")
        try manager.createDirectory(at: staging, withIntermediateDirectories: false)

        do {
            switch operation {
            case .copy: try manager.copyItem(at: source, to: incoming)
            case .move: try manager.moveItem(at: source, to: incoming)
            }
            if replace, try itemExists(target, manager: manager) {
                try manager.moveItem(at: target, to: previous)
            }
            // moveItem 不覆盖已存在的目标，包括在用户确认后由其他进程新建的项目。
            try manager.moveItem(at: incoming, to: target)
        } catch {
            var recoveryProblems: [String] = []

            do {
                if try itemExists(previous, manager: manager) {
                    try manager.moveItem(at: previous, to: target)
                }
            } catch {
                recoveryProblems.append(localized("原目标保存在 \(previous.path)：\(error.localizedDescription)"))
            }
            if operation == .move {
                do {
                    if try itemExists(incoming, manager: manager) {
                        // 如果源位置已被其他程序占用，moveItem 会拒绝覆盖，保留恢复文件。
                        try manager.moveItem(at: incoming, to: source)
                    }
                } catch {
                    recoveryProblems.append(localized("移动中的项目保存在 \(incoming.path)：\(error.localizedDescription)"))
                }
            }

            if recoveryProblems.isEmpty {
                do { try manager.removeItem(at: staging) }
                catch { recoveryProblems.append(localized("临时项目保存在 \(staging.path)：\(error.localizedDescription)")) }
            }
            let recovery = recoveryProblems.isEmpty ? "" : "\n" + recoveryProblems.joined(separator: "\n")
            throw TransferError(error.localizedDescription + recovery)
        }

        do { try manager.removeItem(at: staging) }
        catch {
            return operation == .move
                ? localized("移动已完成，但临时项目未能清理：\(staging.path)\n\(error.localizedDescription)")
                : localized("复制已完成，但临时项目未能清理：\(staging.path)\n\(error.localizedDescription)")
        }
        return nil
    }

    private static func uniqueSources(_ sources: [URL]) -> [URL] {
        var seen: Set<URL> = []
        return sources.map(\.standardizedFileURL).filter { seen.insert(entryLocation($0)).inserted }
    }

    /// 解析父目录的符号链接，但保留最后一级：复制或移动的是符号链接本身。
    private static func entryLocation(_ url: URL) -> URL {
        url.deletingLastPathComponent().resolvingSymlinksInPath()
            .appendingPathComponent(url.lastPathComponent).standardizedFileURL
    }

    private static func isDescendant(_ url: URL, of directory: URL) -> Bool {
        let child = url.pathComponents
        let parent = directory.pathComponents
        return child.count > parent.count && child.starts(with: parent)
    }

    private static func itemExists(_ url: URL, manager: FileManager) throws -> Bool {
        do {
            _ = try manager.attributesOfItem(atPath: url.path)
            return true
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return false
        }
    }

    private static func availableName(for target: URL, preservesExtension: Bool, manager: FileManager) throws -> URL {
        let ext = preservesExtension ? target.pathExtension : ""
        let name = ext.isEmpty ? target.lastPathComponent : target.deletingPathExtension().lastPathComponent
        var number = 2
        while true {
            let candidate = target.deletingLastPathComponent().appendingPathComponent(
                "\(name) \(number)" + (ext.isEmpty ? "" : ".\(ext)")
            )
            if try !itemExists(candidate, manager: manager) { return candidate }
            number += 1
        }
    }
}

private struct TransferError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
