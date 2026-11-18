import Cocoa
import FinderSync
import OSLog
import RightHandKit

final class FinderSync: FIFinderSync {
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "FinderExtension")
    private let agent = AgentClient()
    private let configCache = ConfigCache(logger: Logger(subsystem: SharedConstants.appBundleID, category: "Config"))
    private var actionsByTag: [Int: MenuAction] = [:]
    private var destinationsByTag: [Int: String] = [:]

    private var pendingRequest: AgentRequest?

    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [URL(filePath: "/", directoryHint: .isDirectory)]
        logger.info("访达扩展已启动")
    }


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
