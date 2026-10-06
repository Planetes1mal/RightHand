import FinderSync
import Observation
import OSLog
import ServiceManagement
import RightHandKit

/// 设置窗口的状态：访达扩展是否启用、后台服务是否注册、连接测试结果。
@Observable
final class AppModel {
    enum ConnectionResult {
        case connected(version: String)
        case failed(String)

        var text: String {
            switch self {
            case .connected(let version): "连接正常（后台服务 \(version)）"
            case .failed(let reason): "连接失败：\(reason)"
            }
        }
    }

    private(set) var extensionEnabled = false
    private(set) var agentStatus: AgentStatus = .notRegistered
    private(set) var connectionResult: ConnectionResult?
    private(set) var lastError: String?

    @ObservationIgnored private let agentService = SMAppService.agent(plistName: SharedConstants.agentPlistName)
    @ObservationIgnored private let client = AgentClient()
    @ObservationIgnored private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Settings")

    var agentRowStatus: RowStatus {
        agentStatus == .enabled ? .ok(agentStatus.text) : .attention(agentStatus.text)
    }

    func refresh() {
        extensionEnabled = FIFinderSyncController.isExtensionEnabled
        agentStatus = AgentStatus(agentService.status)
    }

    func enableAgent() {
        do {
            try agentService.register()
            lastError = nil
        } catch {
            lastError = "启用后台服务失败：\(error.localizedDescription)"
        }
        refresh()
        if agentStatus == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    func disableAgent() {
        agentService.unregister { [weak self] error in
            Task { @MainActor in
                if let error {
                    self?.lastError = "停用后台服务失败：\(error.localizedDescription)"
                }
                self?.refresh()
            }
        }
    }

    func openExtensionSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func testConnection() async {
        do {
            let version = try await client.ping()
            connectionResult = .connected(version: version)
            logger.notice("连接后台服务：正常（版本 \(version, privacy: .public)）")
        } catch {
            connectionResult = .failed(error.localizedDescription)
            logger.error("连接后台服务：失败（\(error.localizedDescription, privacy: .public)）")
        }
    }
}
