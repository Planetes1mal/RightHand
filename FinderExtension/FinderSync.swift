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
    private let configCache = ConfigCache(logger: Logger(subsystem: SharedConstants.appBundleID, category: "Config"))
    private var actionsByTag: [Int: MenuAction] = [:]
    private var destinationsByTag: [Int: String] = [:]

    /// 菜单生成时固定操作对象，点击时沿用同一份路径和场景。
    private var pendingRequest: AgentRequest?

    override init() {
        super.init()
        // 监控根目录，让菜单在所有位置都出现（外接磁盘挂在 /Volumes 下，也包括在内）
        FIFinderSyncController.default().directoryURLs = [URL(filePath: "/", directoryHint: .isDirectory)]
        logger.info("访达扩展已启动")
    }

    // MARK: - 菜单

    /// 工具栏按钮的名字。访达可能在生成菜单之前就来问，先读一次配置，把语言套用上。
    private var toolbarName: String {
        _ = configCache.current()
        return Localization.string("右手", bundle: .main)
    }

    override var toolbarItemName: String { toolbarName }
    override var toolbarItemToolTip: String { toolbarName }
    override var toolbarItemImage: NSImage {
        NSImage(systemSymbolName: "hand.point.up.left", accessibilityDescription: toolbarName) ?? NSImage()
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        actionsByTag.removeAll()
        destinationsByTag.removeAll()
        let context = MenuContext(menuKind)
        let controller = FIFinderSyncController.default()
        let selectedURLs = controller.selectedItemURLs() ?? []
        let targetURL = controller.targetedURL()
        pendingRequest = AgentRequest(
            action: "", context: context, paths: selectedURLs.map(PathFormatter.path(of:)),
            targetPath: targetURL.map(PathFormatter.path(of:))
        )
        logger.info("生成菜单：\(context.rawValue, privacy: .public)，目标 \(targetURL?.path ?? "无")，选中 \(selectedURLs.count) 项")
        let kinds: [ItemKind]
        switch context {
        case .items, .toolbar:
            kinds = selectedURLs.map(classify)
        case .container, .sidebar:
            kinds = []
        }
        let selection = MenuSelection(context: context, itemKinds: kinds)
        let menu = NSMenu(title: "")
        let config = configCache.current()
        for entry in MenuLayout.entries(for: selection, config: config, history: TransferHistoryStore.load()) {
            menu.addItem(makeItem(entry))
        }
        return menu
    }

    private func classify(_ url: URL) -> ItemKind {
        let kind: ItemKind
        do {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            kind = values.isDirectory == true && values.isPackage != true ? .folder : .file
            logger.debug("项目分类：\(url.path)，目录 \(values.isDirectory == true)，包 \(values.isPackage == true)，类型 \(kind.rawValue, privacy: .public)")
        } catch {
            kind = url.hasDirectoryPath ? .folder : .file
            logger.debug("项目属性读取失败：\(url.path)，按 URL 分类为 \(kind.rawValue, privacy: .public)，原因 \(error.localizedDescription)")
        }
        return kind
    }

    private func makeItem(_ entry: MenuEntry) -> NSMenuItem {
        switch entry {
        case .separator:
            return .separator()
        case .destination(let operation, let path, let title, let symbol):
            let item = makeItem(.action(.transfer(operation), title: title, symbol: symbol))
            destinationsByTag[item.tag] = path
            item.toolTip = path
            return item
        case .action(let action, let title, let symbol):
            // 不设 target：Finder 会把点击转发给扩展的主对象（也就是 self）
            let item = NSMenuItem(title: title, action: #selector(performMenuAction(_:)), keyEquivalent: "")
            item.tag = actionsByTag.count + 1
            actionsByTag[item.tag] = action
            if !symbol.isEmpty {
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                item.preferredImageVisibility = .visible
            }
            return item
        case .submenu(_, let title, let symbol, let entries):
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            if !symbol.isEmpty {
                item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                item.preferredImageVisibility = .visible
            }
            let submenu = NSMenu(title: title)
            for child in entries {
                submenu.addItem(makeItem(child))
            }
            item.submenu = submenu
            return item
        }
    }

    // MARK: - 动作

    @objc private func performMenuAction(_ sender: NSMenuItem) {
        guard let action = actionsByTag[sender.tag], var request = pendingRequest else {
            logger.error("未知的菜单 tag：\(sender.tag)")
            return
        }

        request.action = action.id
        request.destinationPath = destinationsByTag[sender.tag]
        logger.info("菜单执行 \(action.id, privacy: .public)：\(request.context.rawValue, privacy: .public)，目标 \(request.targetPath ?? "无")")

        forwardToAgent(request)
    }

    private func forwardToAgent(_ request: AgentRequest) {
        let logger = logger
        agent.perform(request) { result in
            switch result {
            case .success(let response) where !response.ok:
                // 后台服务失败时会自己发通知，这里只记日志
                logger.error("\(request.action, privacy: .public) 失败：\(response.message ?? "")")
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
