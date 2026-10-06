import Cocoa
import FinderSync
import OSLog
import RightHandKit

/// 访达扩展入口：生成右键菜单，把点击转交给后台服务。
///
/// 扩展运行在系统强制的沙盒里，不能写文件也不能执行脚本，
/// 所以这里只负责「出菜单」和「转发」，实际操作都在 RightHandAgent 里完成。
/// 唯一的例外是复制路径：沙盒允许写剪贴板，直接在这里做，省一次进程间通信。
final class FinderSync: FIFinderSync {
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "FinderExtension")
    private let agent = AgentClient()

    /// 最近一次弹出的菜单类型。点击菜单项时系统不会告诉我们是从哪种菜单点的，只能先记下来。
    private var lastMenuKind: FIMenuKind = .contextualMenuForItems

    override init() {
        super.init()
        // 监控根目录，让菜单在所有位置都出现（外接磁盘挂在 /Volumes 下，也包括在内）
        FIFinderSyncController.default().directoryURLs = [URL(filePath: "/", directoryHint: .isDirectory)]
        logger.info("访达扩展已启动")
    }

    // MARK: - 菜单

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        lastMenuKind = menuKind

        let menu = NSMenu(title: "")
        menu.addItem(item(.copyPath, title: "复制路径", symbol: "doc.on.clipboard"))
        menu.addItem(item(.openInTerminal, title: "在终端打开", symbol: "apple.terminal"))
        menu.addItem(item(.openInEditor, title: "用 VS Code 打开", symbol: "chevron.left.forwardslash.chevron.right"))

        let more = NSMenu(title: "右手")
        more.addItem(item(.agentSelfTest, title: "测试后台服务", symbol: "stethoscope"))
        let moreItem = NSMenuItem(title: "右手", action: nil, keyEquivalent: "")
        moreItem.image = NSImage(systemSymbolName: "hand.point.up.left", accessibilityDescription: nil)
        moreItem.submenu = more
        menu.addItem(moreItem)

        return menu
    }

    private func item(_ action: BuiltinAction, title: String, symbol: String) -> NSMenuItem {
        // 不设 target：Finder 会把点击转发给扩展的主对象（也就是 self）
        let item = NSMenuItem(title: title, action: #selector(performMenuAction(_:)), keyEquivalent: "")
        item.tag = action.menuTag
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    // MARK: - 动作

    @objc private func performMenuAction(_ sender: NSMenuItem) {
        guard let action = BuiltinAction(menuTag: sender.tag) else {
            logger.error("未知的菜单 tag：\(sender.tag)")
            return
        }

        let controller = FIFinderSyncController.default()
        let request = AgentRequest(
            action: action.rawValue,
            context: MenuContext(lastMenuKind),
            paths: (controller.selectedItemURLs() ?? []).map(PathFormatter.path(of:)),
            targetPath: controller.targetedURL().map(PathFormatter.path(of:))
        )

        if action == .copyPath {
            copyPaths(request.subjectPaths)
        } else {
            forwardToAgent(request)
        }
    }

    private func copyPaths(_ paths: [String]) {
        guard !paths.isEmpty else { return }
        let text = PathFormatter.string(for: paths.map { URL(filePath: $0) }, format: .fullPath)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func forwardToAgent(_ request: AgentRequest) {
        let logger = logger
        agent.perform(request) { result in
            switch result {
            case .success(let response) where !response.ok:
                // 后台服务失败时会自己发通知，这里只记日志
                logger.error("\(request.action, privacy: .public) 失败：\(response.message ?? "", privacy: .public)")
            case .success:
                break
            case .failure(let error):
                logger.error("连不上后台服务：\(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

private extension MenuContext {
    init(_ kind: FIMenuKind) {
        switch kind {
        case .contextualMenuForItems: self = .items
        case .contextualMenuForContainer: self = .container
        case .contextualMenuForSidebar: self = .sidebar
        case .toolbarItemMenu: self = .toolbar
        @unknown default: self = .items
        }
    }
}
