import AppKit
import Observation
import OSLog
import RightHandKit
import SwiftUI

/// 主线程上的新建流程。用户输入名称期间不占用 XPC 回复。
@Observable
final class NewItemController: NSObject {
    static let shared = NewItemController()

    private(set) var name = ""
    private(set) var finalName: String?
    private(set) var validationMessage: String?
    private var kind: NewItemKind = .folder
    private var directory: URL?
    @ObservationIgnored private var panel: NewItemPanel?
    @ObservationIgnored private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "NewItem")

    func present(in directory: URL, kind: NewItemKind) {
        if let panel {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        self.directory = directory
        self.kind = kind
        do {
            let existing = try existingNames()
            name = FileNaming.suggestedName(for: kind, existingNames: existing)
            finalName = name
            validationMessage = nil
        } catch {
            reportFailure(error, in: directory)
            return
        }

        let panel = NewItemPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 190),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = localized("新建 \(kind.title)")
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.cancel() }
        panel.contentView = NSHostingView(rootView: NewItemView(controller: self, kind: kind).pinnedLanguage())
        self.panel = panel
        // 鼠标所在屏幕可能不是主屏幕，按该屏幕的可见区域居中。
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.midY - panel.frame.height / 2))
        }
        logger.info("开始新建 \(kind.title, privacy: .public)，目标文件夹 \(directory.path)")
        panel.makeKeyAndOrderFront(nil)
    }

    func updateName(_ input: String) {
        name = input
        validate()
    }

    func create() {
        // 再读一次目录，避免命名窗口打开后其他进程创建了同名项目。
        validate()
        guard validationMessage == nil, let finalName, let directory else { return }
        let destination = directory.appending(path: finalName)
        do {
            switch kind {
            case .folder:
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
            case .file(let template):
                if let resourceName = template.resourceName {
                    guard let resource = Bundle.main.url(forResource: resourceName, withExtension: template.fileExtension) else {
                        throw CreationError.missingTemplate(template.title)
                    }
                    try FileManager.default.copyItem(at: resource, to: destination)
                } else {
                    try Data().write(to: destination, options: .withoutOverwriting)
                }
            }
            logger.info("新建成功：\(destination.path)")
            closePanel()
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        } catch {
            closePanel()
            reportFailure(error, in: directory)
        }
    }

    func cancel() {
        logger.debug("取消新建")
        closePanel()
    }

    private func validate() {
        switch FileNaming.resolve(name, for: kind) {
        case .failure(let error):
            finalName = nil
            validationMessage = error.localizedDescription
        case .success(let resolved):
            finalName = resolved
            do {
                let duplicate = try existingNames().contains { $0.lowercased() == resolved.lowercased() }
                validationMessage = duplicate ? localized("这里已经有「\(resolved)」了") : nil
            } catch {
                if let directory {
                    closePanel()
                    reportFailure(error, in: directory)
                }
            }
        }
    }

    private func existingNames() throws -> Set<String> {
        guard let directory else { return [] }
        return Set(try FileManager.default.contentsOfDirectory(atPath: directory.path))
    }

    private func closePanel() {
        panel?.close()
        panel = nil
        directory = nil
    }

    private func reportFailure(_ error: any Error, in directory: URL) {
        logger.error("新建失败，目标文件夹 \(directory.path)，原因 \(error.localizedDescription)")
        var body = localized("在「\(directory.path)」新建失败：\(error.localizedDescription)")
        if Self.isPermissionError(error as NSError) {
            body += "\n" + localized("请到「系统设置 → 隐私与安全性 → 文件与文件夹」里，给「右手」打开权限。")
        }
        Notifier.post(title: localized("右手：新建没有完成"), body: body)
    }

    private static func isPermissionError(_ error: NSError) -> Bool {
        // 列举已有名称可能先于创建失败，也需要给出文件夹授权指引。
        if error.domain == NSCocoaErrorDomain && (error.code == NSFileWriteNoPermissionError || error.code == NSFileReadNoPermissionError) {
            return true
        }
        if error.domain == NSPOSIXErrorDomain && (error.code == Int(EPERM) || error.code == Int(EACCES)) { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError { return isPermissionError(underlying) }
        return false
    }

    private enum CreationError: LocalizedError {
        case missingTemplate(String)

        var errorDescription: String? {
            switch self {
            case .missingTemplate(let title): localized("找不到「\(title)」的内置模板，请重新安装右手")
            }
        }
    }
}

extension NewItemController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        panel = nil
        directory = nil
    }
}
