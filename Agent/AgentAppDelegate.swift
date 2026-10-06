import AppKit
import OSLog
import RightHandKit

final class AgentAppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Agent")
    private let service = AgentService()
    private var listener: NSXPCListener?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 只有由 launchd 按 LaunchAgent 配置启动时，才能拿到这个 Mach 服务名
        let listener = NSXPCListener(machServiceName: SharedConstants.agentMachServiceName)
        let clients = [SharedConstants.appBundleID, SharedConstants.extensionBundleID]
        if let requirement = CodeSigning.peerRequirement(identifiers: clients) {
            // 不满足要求的连接在到达 delegate 之前就会被系统拒绝
            listener.setConnectionCodeSigningRequirement(requirement)
        } else {
            logger.warning("当前构建没有 Team ID，不校验调用方签名")
        }
        listener.delegate = service
        listener.resume()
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
