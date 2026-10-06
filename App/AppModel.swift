import FinderSync
import Observation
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
    private(set) var agentStatus: SMAppService.Status = .notRegistered
    private(set) var connectionResult: ConnectionResult?
    private(set) var lastError: String?

    @ObservationIgnored private let agentService = SMAppService.agent(plistName: SharedConstants.agentPlistName)
    @ObservationIgnored private let client = AgentClient()

    var agentRowStatus: RowStatus {
        switch agentStatus {
        case .enabled: .ok("已启用")
        case .requiresApproval: .attention("需要在系统设置里允许")
        case .notFound: .attention("安装包里找不到服务配置")
        default: .attention("未启用")
        }
    }

    func refresh() {
        extensionEnabled = FIFinderSyncController.isExtensionEnabled
        agentStatus = agentService.status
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
            connectionResult = .connected(version: try await client.ping())
        } catch {
            connectionResult = .failed(error.localizedDescription)
        }
    }
}
