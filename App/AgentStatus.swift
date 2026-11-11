import Foundation
import ServiceManagement
import RightHandKit

/// 后台服务的注册状态。界面和命令行共用这一套说法。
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
            // SMAppService 对从没注册过的服务也会报 .notFound，要自己确认配置文件到底在不在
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

    /// 构建阶段生成的 LaunchAgent 配置（见 scripts/xcode/generate-launch-agent-plist.sh）
    private static var configurationExists: Bool {
        let url = Bundle.main.bundleURL
            .appending(path: "Contents/Library/LaunchAgents")
            .appending(path: SharedConstants.agentPlistName)
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}
