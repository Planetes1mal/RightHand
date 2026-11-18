import Foundation
import ServiceManagement
import RightHandKit

enum AgentStatus {
    case enabled
    case requiresApproval
    case notRegistered
    case missingConfiguration

    init(_ status: SMAppService.Status) {
        switch status {
        case .enabled:
            self = .enabled
        case .requiresApproval:
            self = .requiresApproval
        default:
            self = Self.configurationExists ? .notRegistered : .missingConfiguration
        }
    }

    var text: String {
        switch self {
        case .enabled: localized("已启用")
        case .requiresApproval: localized("需要在系统设置里允许")
        case .notRegistered: localized("未启用")
        case .missingConfiguration: localized("安装包里缺少后台服务配置")
        }
    }

    private static var configurationExists: Bool {
        let url = Bundle.main.bundleURL
            .appending(path: "Contents/Library/LaunchAgents")
            .appending(path: SharedConstants.agentPlistName)
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}
