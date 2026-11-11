import AppKit
import OSLog
import RightHandKit

final class AgentAppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Agent")
    private let quickMenu = QuickMenuController(config: ActionRunner.configCache.current())
    private var service: AgentService?
    private var listener: NSXPCListener?

    func applicationDidFinishLaunching(_ notification: Notification) {
        quickMenu.apply(ActionRunner.configCache.current())

        // 只有由 launchd 按 LaunchAgent 配置启动时，才能拿到这个 Mach 服务名
        let listener = NSXPCListener(machServiceName: SharedConstants.agentMachServiceName)
        let clients = [SharedConstants.appBundleID, SharedConstants.extensionBundleID]
        if let requirement = CodeSigning.peerRequirement(identifiers: clients) {
            // 不满足要求的连接在到达 delegate 之前就会被系统拒绝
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

    /// 打开外层的设置 App。后台服务位于 RightHand.app/Contents/Library/LoginItems/ 里。
    func openSettingsApp() {
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent() // LoginItems
            .deletingLastPathComponent() // Library
            .deletingLastPathComponent() // Contents
            .deletingLastPathComponent() // RightHand.app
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
            quickMenu.apply(config)
            MenuBarIcon.shared.apply(config)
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
