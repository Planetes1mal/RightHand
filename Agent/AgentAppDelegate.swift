import AppKit
import OSLog
import RightHandKit

final class AgentAppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Agent")
    private let quickMenu = QuickMenuController(config: ActionRunner.configCache.current())
    private var viewTask: Task<Void, Never>?
    private var activeView: (target: FinderFolderTarget, rule: FinderViewRule)?
    private(set) lazy var navigation = FinderNavigationController { [weak self] target in
        self?.applyView(to: target)
    }

    private func applyView(to target: FinderFolderTarget) {
        cancelView()
        let settings = ActionRunner.configCache.current().finderEnhancements
        guard let rule = settings.viewRule(for: target.url), rule != FinderViewRule() else { return }
        activeView = (target, rule)
        viewTask = Task { [weak self] in
            await FinderViewApplier.apply(rule, to: target)
            guard !Task.isCancelled, let self else { return }
            if FinderFolderTarget.current() != target { navigation.retryViewOnReturn(to: target) }
            activeView = nil
            viewTask = nil
        }
    }

    private func cancelView() {
        viewTask?.cancel()
        if let activeView { navigation.retryViewOnReturn(to: activeView.target) }
        activeView = nil
        viewTask = nil
    }

    private var service: AgentService?
    private var listener: NSXPCListener?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let config = ActionRunner.configCache.current()
        quickMenu.apply(config)
        navigation.apply(config)

        let listener = NSXPCListener(machServiceName: SharedConstants.agentMachServiceName)
        let clients = [SharedConstants.appBundleID, SharedConstants.extensionBundleID]
        if let requirement = CodeSigning.peerRequirement(identifiers: clients) {
            listener.setConnectionCodeSigningRequirement(requirement)
        } else {
            logger.warning("当前构建没有 Team ID，不校验调用方签名")
        }
        let service = AgentService(commands: self)
        listener.delegate = service
        listener.resume()
        self.service = service
        self.listener = listener
        logger.info("后台服务已启动：\(SharedConstants.agentMachServiceName, privacy: .public)")
    }

    func openSettingsApp() {
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
    }
}

extension AgentAppDelegate: AgentCommandHandling {
    func handle(_ command: AgentCommand) async -> AgentResponse {
        switch command {
        case .status:
            break
        case .reloadConfig:
            let config = ActionRunner.configCache.reload()
            if let activeView, config.finderEnhancements.viewRule(for: activeView.target.url) != activeView.rule {
                cancelView()
            }
            quickMenu.apply(config)
            navigation.apply(config)
            MenuBarIcon.shared.apply(config)
        case .showFinderQuickGo:
            navigation.showQuickGo()
            return .success
        case .reopenFinderFolder:
            navigation.reopenLastClosed()
            return .success
        case .captureFinderWindowFrame:
            guard let frame = navigation.captureWindowFrame() else {
                return .failure(localized("请先打开一个未进入全屏的访达窗口，并允许右手使用辅助功能。"))
            }
            return AgentResponse(ok: true, windowFrame: frame)
        case .requestAccessibility:
            quickMenu.requestAccessibility()
        case .requestFinderAutomation:
            _ = await FinderAutomation.checkInBackground(ask: true)
        }
        let status = AgentRuntimeStatus(
            accessibilityTrusted: quickMenu.accessibilityTrusted,
            quickMenuActive: quickMenu.isActive,
            finderAutomation: await FinderAutomation.checkInBackground(ask: false)
        )
        logger.info("""
            状态：辅助功能 \(status.accessibilityTrusted ? "已授权" : "未授权", privacy: .public)，\
            快捷键监听 \(status.quickMenuActive ? "已运行" : "未运行", privacy: .public)，\
            控制访达 \(status.finderAutomation.rawValue, privacy: .public)
            """)
        return AgentResponse(ok: true, status: status)
    }
}
