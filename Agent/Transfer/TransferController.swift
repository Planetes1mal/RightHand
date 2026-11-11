import AppKit
import OSLog
import RightHandKit

/// 每次处理一个请求。菜单点击后立即交还 XPC，文件操作在后台任务中执行。
@MainActor
final class TransferController {
    static let shared = TransferController()

    private struct PendingTransfer {
        let request: AgentRequest
        let operation: TransferOperation
    }

    private var pending: [PendingTransfer] = []
    private var task: Task<Void, Never>?
    private var progress: (operation: TransferOperation, count: Int, destination: URL)?
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Transfer")

    func start(_ request: AgentRequest, operation: TransferOperation) {
        guard !request.paths.isEmpty else {
            showMessage(title: localized("没有选中项目"), message: operation == .move
                ? localized("请先在 Finder 中选中要移动的文件或文件夹。") : localized("请先在 Finder 中选中要复制的文件或文件夹。"))
            return
        }
        pending.append(PendingTransfer(request: request, operation: operation))
        if let progress {
            TransferNotice.shared.showProgress(operation: progress.operation, count: progress.count,
                                               destination: progress.destination, queued: pending.count)
        }
        processNext()
    }

    private func processNext() {
        guard task == nil, !pending.isEmpty else { return }
        let next = pending.removeFirst()
        task = Task { [weak self] in
            guard let self else { return }
            await self.perform(next)
            self.task = nil
            self.processNext()
        }
    }

    private func perform(_ transfer: PendingTransfer) async {
        let request = transfer.request
        let operation = transfer.operation
        let destination: URL
        if let path = request.destinationPath {
            destination = URL(filePath: path, directoryHint: .isDirectory)
        } else {
            guard let chosen = await chooseDestination(for: operation) else { return }
            destination = chosen
        }

        let sources = request.paths.map { URL(filePath: $0) }
        progress = (operation, sources.count, destination)
        TransferNotice.shared.showProgress(operation: operation, count: sources.count,
                                           destination: destination, queued: pending.count)
        logger.info("开始\(operation.verb, privacy: .public)，共 \(sources.count) 项，目标 \(destination.path)")

        let result = await Task.detached(priority: .userInitiated) {
            await FileTransferEngine.run(sources: sources, to: destination, operation: operation) { conflict in
                await self.resolve(conflict)
            }
        }.value
        progress = nil
        TransferNotice.shared.dismiss()

        var historyError: String?
        if !result.completed.isEmpty {
            do {
                try TransferHistoryStore.record(destination.path)
            } catch {
                historyError = error.localizedDescription
                logger.error("文件操作成功，但记录最近目录失败：\(error.localizedDescription)")
            }
        }

        let summary = summary(for: result)
        logger.info("\(operation.verb, privacy: .public)结束：成功 \(result.completed.count)，跳过 \(result.skipped.count)，失败 \(result.failures.count)，清理提示 \(result.warnings.count)，取消 \(result.cancelled)")
        if !result.failures.isEmpty || !result.warnings.isEmpty || historyError != nil {
            showProblems(result, historyError: historyError)
        }
        let moved = result.moved
        TransferNotice.shared.showResult(title: summary, detail: destination.path,
                                         destination: result.completed.isEmpty ? nil : destination,
                                         attention: result.cancelled || !result.failures.isEmpty
                                             || !result.warnings.isEmpty || historyError != nil || result.completed.isEmpty,
                                         undo: moved.isEmpty ? nil : { [weak self] in self?.undo(moved) })
    }

    /// 把刚移动的项目放回原处。放不回去的留在目标文件夹里，并说明原因。
    private func undo(_ moved: [TransferredItem]) {
        Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) { FileTransferEngine.undoMove(moved) }.value
            guard let self else { return }
            self.logger.info("撤销移动：放回 \(outcome.restored.count) 项，未放回 \(outcome.failures.count) 项")
            if !outcome.failures.isEmpty {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = localized("有 \(outcome.failures.count) 项没有放回原处")
                alert.informativeText = outcome.failures.map { "\($0.source.path)\n\($0.message)" }.joined(separator: "\n\n")
                alert.addButton(withTitle: localized("好"))
                alert.window.level = .floating
                alert.runModal()
            }
            guard let origin = outcome.restored.first?.deletingLastPathComponent() else { return }
            TransferNotice.shared.showResult(title: localized("已放回 \(outcome.restored.count) 项"), detail: origin.path,
                                             destination: origin, attention: !outcome.failures.isEmpty)
        }
    }

    private func chooseDestination(for operation: TransferOperation) async -> URL? {
        let panel = NSOpenPanel()
        panel.title = operation.title
        panel.prompt = operation == .move ? localized("移动到这里") : localized("复制到这里")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.level = .floating
        return await withCheckedContinuation { continuation in
            panel.begin { response in
                continuation.resume(returning: response == .OK ? panel.url : nil)
            }
            panel.makeKeyAndOrderFront(nil)
        }
    }

    private func resolve(_ conflict: TransferConflict) -> TransferConflictResolution {
        let alert = NSAlert()
        alert.messageText = localized("目标中已有「\(conflict.destination.lastPathComponent)」")
        alert.informativeText = localized("目标文件夹：\(conflict.destination.deletingLastPathComponent().path)\n替换会替换整个目标项目，文件夹不会合并。")
        alert.addButton(withTitle: localized("保留两份"))
        alert.addButton(withTitle: localized("跳过"))
        alert.addButton(withTitle: localized("替换"))
        alert.addButton(withTitle: localized("停止"))
        alert.buttons[3].keyEquivalent = "\u{1b}"
        alert.window.level = .floating
        let choice = alert.runModal()
        switch choice {
        case .alertFirstButtonReturn: return .keepBoth
        case .alertSecondButtonReturn: return .skip
        case .alertThirdButtonReturn: return .replace
        default: return .cancel
        }
    }

    private func summary(for result: TransferResult) -> String {
        var parts: [String] = []
        let moving = result.operation == .move
        if !result.completed.isEmpty {
            let count = result.completed.count
            parts.append(moving ? localized("已移动 \(count) 项") : localized("已复制 \(count) 项"))
        }
        if !result.skipped.isEmpty { parts.append(localized("跳过 \(result.skipped.count) 项")) }
        if !result.failures.isEmpty { parts.append(localized("\(result.failures.count) 项未完成")) }
        if result.cancelled { parts.append(localized("已停止")) }
        if parts.isEmpty { return moving ? localized("没有移动任何项目") : localized("没有复制任何项目") }
        return parts.joined(separator: localized("，"))
    }

    private func showProblems(_ result: TransferResult, historyError: String?) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = summary(for: result)
        var details = result.failures.map { "\($0.source.path)\n\($0.message)" }
        details += result.warnings.map { localized("清理提示：\n\($0)") }
        if let historyError {
            details.append(localized("文件操作结果已保留，但最近目录没有保存：\n\(historyError)"))
        }
        alert.informativeText = localized("目标文件夹：\(result.destination.path)")
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 520, height: 180))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let text = NSTextView(frame: scroll.contentView.bounds)
        text.isEditable = false
        text.isSelectable = true
        text.font = .systemFont(ofSize: 12)
        text.textContainerInset = NSSize(width: 8, height: 8)
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.string = details.joined(separator: "\n\n")
        scroll.documentView = text
        alert.accessoryView = scroll
        alert.addButton(withTitle: localized("好"))
        alert.window.level = .floating
        alert.runModal()
    }

    private func showMessage(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: localized("好"))
        alert.window.level = .floating
        alert.runModal()
    }
}
