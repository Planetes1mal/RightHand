import Foundation

/// 右键菜单是从哪里弹出来的。
public enum MenuContext: String, Codable, Sendable {
    /// 右键选中的文件或文件夹
    case items
    /// 右键访达窗口的空白处
    case container
    /// 右键侧边栏里的位置
    case sidebar
    /// 点访达工具栏上的按钮
    case toolbar
}

/// 设置 App 发给后台服务的控制命令。
///
/// 和菜单动作共用 `perform` 接口（放在 `AgentRequest.action` 里），这样不用改 XPC 协议。
/// 统一用 `agent.` 前缀，和菜单动作的 ID 区分开。
public enum AgentCommand: String, Codable, Sendable, CaseIterable {
    /// 查询运行状态，回复里带 `AgentRuntimeStatus`
    case status = "agent.status"
    /// 重新读取配置文件
    case reloadConfig = "agent.reloadConfig"
    /// 请求辅助功能权限，系统会弹出授权提示
    case requestAccessibility = "agent.requestAccessibility"
    /// 请求控制访达的权限（自动化），还没问过时系统会弹出授权提示
    case requestFinderAutomation = "agent.requestFinderAutomation"
}

/// 「自动化」类权限（控制另一个 App）的状态。
public enum AutomationPermission: String, Codable, Sendable {
    case granted
    case denied
    /// 还没问过用户
    case notDetermined
    /// 查不到，比如目标 App 没在运行
    case unknown
}

/// 后台服务的运行状态。
public struct AgentRuntimeStatus: Codable, Sendable, Equatable {
    /// 后台服务是否已获得辅助功能权限（快捷键监听需要）
    public var accessibilityTrusted: Bool
    /// 快捷键监听是否正在运行，包含菜单和各复制格式的快捷键。
    public var quickMenuActive: Bool
    /// 能否控制访达（快捷键读取选中项需要）
    public var finderAutomation: AutomationPermission

    public init(accessibilityTrusted: Bool, quickMenuActive: Bool, finderAutomation: AutomationPermission) {
        self.accessibilityTrusted = accessibilityTrusted
        self.quickMenuActive = quickMenuActive
        self.finderAutomation = finderAutomation
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessibilityTrusted = try container.decode(Bool.self, forKey: .accessibilityTrusted)
        quickMenuActive = try container.decode(Bool.self, forKey: .quickMenuActive)
        finderAutomation = try container.decodeIfPresent(AutomationPermission.self, forKey: .finderAutomation) ?? .unknown
    }
}

/// 访达扩展发给后台服务的请求。
public struct AgentRequest: Codable, Sendable, Equatable {
    /// 动作 ID，对应 `MenuAction.id` 或 `AgentCommand.rawValue`
    public var action: String
    /// 菜单是从哪里弹出来的
    public var context: MenuContext
    /// 选中项目的路径。侧边栏场景是被右键的位置，空白处时通常为空。
    public var paths: [String]
    /// 右键所在的文件夹，或者被右键的那个项目
    public var targetPath: String?
    /// 文件归档的目标目录；nil 时由后台服务弹出目录选择窗口。
    public var destinationPath: String?

    public init(action: String, context: MenuContext, paths: [String], targetPath: String?, destinationPath: String? = nil) {
        self.action = action
        self.context = context
        self.paths = paths
        self.targetPath = targetPath
        self.destinationPath = destinationPath
    }

    /// 控制命令的请求，不涉及任何文件。
    public init(command: AgentCommand) {
        self.init(action: command.rawValue, context: .items, paths: [], targetPath: nil)
    }

    /// 动作的操作对象：空白处使用当前文件夹，侧边栏使用被右键的位置。
    public var subjectPaths: [String] {
        switch context {
        case .sidebar:
            // 侧边栏的 targetPath 可能仍是窗口当前目录，实际位置来自选中项。
            if let path = paths.first { return [path] }
            return targetPath.map { [$0] } ?? []
        case .container:
            if let targetPath { return [targetPath] }
            return paths
        case .items, .toolbar:
            if !paths.isEmpty { return paths }
            return targetPath.map { [$0] } ?? []
        }
    }
}

/// 后台服务对请求的回复。
public struct AgentResponse: Codable, Sendable, Equatable {
    public var ok: Bool
    /// 失败原因，或者要给用户看的提示
    public var message: String?
    /// 后台服务的运行状态，只有控制命令的回复里才有
    public var status: AgentRuntimeStatus?

    public init(ok: Bool, message: String? = nil, status: AgentRuntimeStatus? = nil) {
        self.ok = ok
        self.message = message
        self.status = status
    }

    public static let success = AgentResponse(ok: true)

    public static func failure(_ message: String) -> AgentResponse {
        AgentResponse(ok: false, message: message)
    }
}
