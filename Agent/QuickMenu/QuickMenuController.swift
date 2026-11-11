import AppKit
import ApplicationServices
import OSLog
import RightHandKit

/// 访达里的快捷键：呼出右手菜单，或直接用指定格式复制。
/// 作用于当前选中的项目；没有选中时作用于当前文件夹。
///
/// 访达扩展的菜单项只能排在右键菜单底部，这是给常用操作的快速入口。
final class QuickMenuController: NSObject {
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "QuickMenu")
    private var config: RightHandConfig
    private var monitor: HotKeyMonitor!
    /// 开启了但还没有辅助功能权限时，定时检查，用户授权后自动开始监听
    private var permissionTimer: Timer?
    /// 当前弹出的菜单针对的项目；点菜单项时补上动作 ID
    private var pendingRequest: AgentRequest?
    private var actionsByTag: [Int: MenuAction] = [:]
    private var destinationsByTag: [Int: String] = [:]
    private var isHandlingShortcut = false

    init(config: RightHandConfig) {
        self.config = config
        super.init()
        monitor = HotKeyMonitor(bindings: Self.bindings(for: config)) { [weak self] target in
            self?.perform(target)
        }
    }

    var isActive: Bool { monitor.isRunning }
    var accessibilityTrusted: Bool { AXIsProcessTrusted() }

    /// 按设置开启或关闭快捷键监听。
    func apply(_ config: RightHandConfig) {
        self.config = config
        let bindings = Self.bindings(for: config)
        monitor.update(bindings: bindings)
        guard !bindings.isEmpty else {
            monitor.stop()
            stopWaitingForPermission()
            logger.info("快捷键监听已停止：没有启用的快捷键")
            return
        }
        if monitor.start() {
            stopWaitingForPermission()
        } else if AXIsProcessTrusted() {
            // 有权限还失败，重试也没用，记一次错误就停
            logger.error("快捷键监听没能启用：有辅助功能权限，但创建事件监听失败")
            stopWaitingForPermission()
        } else {
            logger.notice("快捷键监听暂未生效：缺少辅助功能权限")
            waitForPermission()
        }
    }

    private static func bindings(for config: RightHandConfig) -> [HotKeyMonitor.Binding] {
        var bindings: [HotKeyMonitor.Binding] = []
        if config.quickMenu.enabled {
            bindings.append(.init(target: .quickMenu, hotKey: config.quickMenu.hotKey))
        }
        for shortcut in config.shortcuts where shortcut.enabled {
            bindings.append(.init(target: .copy(shortcut.action), hotKey: shortcut.hotKey))
        }
        return bindings
    }

    /// 让系统弹出辅助功能授权提示。授权后由定时检查自动开始监听。
    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if !monitor.bindings.isEmpty { waitForPermission() }
    }

    private func waitForPermission() {
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, AXIsProcessTrusted() else { return }
                self.apply(self.config)
            }
        }
    }

    private func stopWaitingForPermission() {
        permissionTimer?.invalidate()
        permissionTimer = nil
    }

    // MARK: - 执行快捷键

    private func perform(_ target: HotKeyMonitor.Target) {
        guard !isHandlingShortcut else { return }
        isHandlingShortcut = true
        if case .copy(let action) = target {
            logger.info("按下格式快捷键：\(action.id, privacy: .public)")
        }
        Task {
            defer { isHandlingShortcut = false }
            // 还没问过时先弹系统授权窗口，等用户选完再继续。不在主线程上等
            let permission = await FinderAutomation.checkInBackground(ask: true)
            switch permission {
            case .granted:
                performAuthorized(target)
            case .denied:
                notifyAutomationDenied()
            case .notDetermined, .unknown:
                logger.error("无法确认控制访达的权限：\(permission.rawValue, privacy: .public)")
            }
        }
    }

    private func notifyAutomationDenied() {
        Notifier.post(
            title: localized("右手需要控制访达的权限"),
            body: localized("请到「系统设置 → 隐私与安全性 → 自动化」里，允许「右手」控制「访达」。")
        )
    }

    private func performAuthorized(_ target: HotKeyMonitor.Target) {
        let snapshot: FinderBridge.Snapshot
        do {
            snapshot = try FinderBridge.snapshot()
        } catch .notPermitted {
            notifyAutomationDenied()
            return
        } catch {
            logger.error("读取访达选中项失败：\(error.localizedDescription, privacy: .public)")
            Notifier.post(title: localized("右手：读取访达选中的项目失败"), body: error.localizedDescription)
            return
        }

        let selected = snapshot.selectedPaths.map { PathFormatter.path(of: URL(filePath: $0)) }
        let targetPath = snapshot.targetPath.map { PathFormatter.path(of: URL(filePath: $0)) }
        let context: MenuContext = selected.isEmpty ? .container : .items
        var request = AgentRequest(action: "", context: context, paths: selected, targetPath: targetPath)
        guard !request.subjectPaths.isEmpty else { return }

        switch target {
        case .quickMenu:
            presentMenu(for: request, snapshot: snapshot)
        case .copy(let action):
            request.action = action.id
            ActionRunner.runReportingFailures(request) { _ in }
        }
    }

    // MARK: - 弹出菜单

    private func presentMenu(for request: AgentRequest, snapshot: FinderBridge.Snapshot) {
        let selection = MenuSelection(context: request.context, itemKinds: snapshot.selectedPaths.map { classify(URL(filePath: $0)) })
        actionsByTag.removeAll()
        destinationsByTag.removeAll()
        let menu = NSMenu(title: localized("右手"))
        menu.addItem(headerItem(for: request))
        menu.addItem(.separator())
        let config = ActionRunner.configCache.current()
        for entry in MenuLayout.entries(for: selection, config: config, history: TransferHistoryStore.load()) {
            menu.addItem(makeItem(entry))
        }

        pendingRequest = request
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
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

    /// 菜单顶部一行灰色说明：这次操作的是哪些项目
    private func headerItem(for request: AgentRequest) -> NSMenuItem {
        let names = request.subjectPaths.map { URL(filePath: $0).lastPathComponent }
        let title = switch request.context {
        case .container, .sidebar: localized("当前文件夹：\(names.first ?? "")")
        case .items, .toolbar: names.count == 1 ? names[0] : localized("已选 \(names.count) 个项目")
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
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
            let item = NSMenuItem(title: title, action: #selector(performMenuItem(_:)), keyEquivalent: "")
            item.target = self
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

    @objc private func performMenuItem(_ sender: NSMenuItem) {
        guard let action = actionsByTag[sender.tag], var request = pendingRequest else { return }
        request.action = action.id
        request.destinationPath = destinationsByTag[sender.tag]
        logger.info("快捷键菜单执行 \(action.id, privacy: .public)，共 \(request.subjectPaths.count) 个对象")
        ActionRunner.runReportingFailures(request) { _ in }
    }
}
