import Darwin
import Foundation

public enum TransferOperation: String, Codable, Sendable, CaseIterable {
    case move, copy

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

private struct FileIdentity: Sendable, Equatable {
    let device: dev_t
    let inode: ino_t

    init?(_ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        device = info.st_dev
        inode = info.st_ino
    }
}

public struct TransferredItem: Sendable, Equatable {
    public let source: URL
    public let target: URL
    fileprivate let targetIdentity: FileIdentity?

    public init(source: URL, target: URL) {
        self.source = source
        self.target = target
        targetIdentity = FileIdentity(target)
    }
}

public struct TransferResult: Sendable {
    public let operation: TransferOperation
    public let destination: URL
    public var completed: [URL]
    public var skipped: [URL]
    public var failures: [TransferFailure]
    public var warnings: [String]
    public var cancelled: Bool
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

    public static func undoMove(_ items: [TransferredItem]) -> (restored: [URL], failures: [TransferFailure]) {
        let manager = FileManager()
        var restored: [URL] = []
        var failures: [TransferFailure] = []
        for item in items.reversed() {
            do {
                guard let identity = item.targetIdentity, identity == FileIdentity(item.target) else {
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
