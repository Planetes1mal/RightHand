import AppKit
import RightHandKit
import SwiftUI

/// 不激活后台 App；完成提示可以点击打开目标文件夹。
@MainActor
final class TransferNotice {
    static let shared = TransferNotice()

    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?

    func showProgress(operation: TransferOperation, count: Int, destination: URL, queued: Int) {
        let queuedText = queued > 0 ? " · " + localized("另有 \(queued) 个操作等待") : ""
        let progressText = operation == .move ? localized("正在移动 \(count) 项") : localized("正在复制 \(count) 项")
        show(title: progressText + queuedText,
             detail: destination.path, destination: nil, progress: true, attention: false)
    }

    func showResult(title: String, detail: String, destination: URL?, attention: Bool = false,
                    undo: (() -> Void)? = nil) {
        show(title: title, detail: detail, destination: destination, progress: false, attention: attention, undo: undo)
    }

    func dismiss() {
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func show(title: String, detail: String, destination: URL?, progress: Bool, attention: Bool,
                      undo: (() -> Void)? = nil) {
        dismiss()
        let size = NSSize(width: 520, height: 76)
        let notice = TransferNoticePanel(contentRect: NSRect(origin: .zero, size: size),
                                         styleMask: [.borderless, .nonactivatingPanel],
                                         backing: .buffered, defer: false)
        notice.isOpaque = false
        notice.backgroundColor = .clear
        notice.hasShadow = true
        notice.hidesOnDeactivate = false
        notice.level = .floating
        notice.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        notice.contentView = TransferNoticeHostingView(rootView: TransferNoticeView(
            title: title, detail: detail, progress: progress, attention: attention,
            canOpenDestination: destination != nil,
            undo: undo.map { undo in { [weak self] in
                self?.dismiss()
                undo()
            } },
            openDestination: { [weak self] in
                guard let destination else { return }
                self?.dismiss()
                if !NSWorkspace.shared.open(destination) {
                    let alert = NSAlert()
                    alert.messageText = localized("无法打开目标文件夹")
                    alert.informativeText = destination.path
                    alert.addButton(withTitle: localized("好"))
                    alert.window.level = .floating
                    alert.runModal()
                }
            },
            dismiss: { [weak self] in self?.dismiss() }
        ).pinnedLanguage())

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let bounds = screen?.visibleFrame ?? NSRect(origin: mouse, size: size)
        let origin = NSPoint(
            x: min(max(mouse.x - size.width / 2, bounds.minX + 8), bounds.maxX - size.width - 8),
            y: min(max(mouse.y - 28 - size.height, bounds.minY + 8), bounds.maxY - size.height - 8)
        )
        notice.setFrame(NSRect(origin: origin, size: size), display: true)
        notice.orderFrontRegardless()
        panel = notice

        if !progress {
            dismissal = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(8)) } catch { return }
                guard let self, self.panel === notice else { return }
                self.dismiss()
            }
        }
    }
}

private final class TransferNoticePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class TransferNoticeHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct TransferNoticeView: View {
    let title: String
    let detail: String
    let progress: Bool
    let attention: Bool
    let canOpenDestination: Bool
    let undo: (() -> Void)?
    let openDestination: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if progress {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: attention ? "exclamationmark.circle" : "checkmark.circle.fill")
                    .foregroundStyle(attention ? Color.secondary : Color.green)
                    .font(.title3)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let undo {
                Button("撤销", action: undo)
                    .controlSize(.small)
            }
            if canOpenDestination {
                Button("打开文件夹", action: openDestination)
                    .controlSize(.small)
            }
            if !progress {
                Button(action: dismiss) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("关闭提示")
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 520, height: 76)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}
