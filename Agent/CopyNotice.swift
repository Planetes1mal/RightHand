import AppKit
import OSLog
import RightHandKit
import SwiftUI

/// 复制后的短暂提示，不激活 App，也不拦截鼠标。
final class CopyNotice {
    static let shared = CopyNotice()
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Agent")
    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?

    func show(text: String, count: Int, style: CopyNoticeStyle) {
        dismissal?.cancel()
        panel?.orderOut(nil)
        panel = nil
        logger.info("复制提示方式：\(style.rawValue, privacy: .public)")
        guard style != .off else { return }

        let firstLine = text.components(separatedBy: "\n").first ?? ""
        let content = style == .content ? (count > 1 ? localized("\(firstLine) 等 \(count) 项") : firstLine) : nil
        let textWidth = content.map {
            ($0 as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)]).width
        } ?? 0
        let width = min(520, max(106, 106 + (content == nil ? 0 : 8 + textWidth)))
        let size = NSSize(width: width, height: 40)
        let notice = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        notice.isOpaque = false
        notice.backgroundColor = .clear
        notice.hasShadow = true
        notice.ignoresMouseEvents = true
        notice.hidesOnDeactivate = false
        notice.level = .statusBar
        notice.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        notice.contentView = NSHostingView(rootView: CopyNoticeView(content: content, width: width).pinnedLanguage())

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let bounds = screen?.visibleFrame ?? NSRect(origin: mouse, size: size)
        let origin = NSPoint(x: min(max(mouse.x - width / 2, bounds.minX + 8), bounds.maxX - width - 8),
                             y: min(max(mouse.y - 28 - size.height, bounds.minY + 8), bounds.maxY - size.height - 8))
        notice.setFrame(NSRect(origin: origin, size: size), display: true)
        notice.orderFrontRegardless()
        panel = notice
        dismissal = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(1200)) } catch { return }
            guard let self, self.panel === notice else { return }
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                notice.orderOut(nil)
            } else {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.18
                    notice.animator().alphaValue = 0
                } completionHandler: {
                    Task { @MainActor in notice.orderOut(nil) }
                }
            }
        }
    }
}

private struct CopyNoticeView: View {
    let content: String?
    let width: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text("已复制").bold().fixedSize()
            if let content {
                Text(content)
                    .font(.system(size: 12, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(width: width, height: 40)
        .background(.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 10))
    }
}
