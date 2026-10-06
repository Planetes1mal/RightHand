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

/// 内置动作。M1 起菜单改由配置生成，这些动作会并入内置动作目录。
public enum BuiltinAction: String, Codable, Sendable, CaseIterable {
    case copyPath = "copy.path"
    case openInTerminal = "open.terminal"
    case openInEditor = "open.editor"
    case agentSelfTest = "debug.selftest"

    /// 菜单项的 tag。Finder 会复制扩展返回的菜单，只有 tag 能可靠地带回来。
    /// 从 1 开始编号，0 是 NSMenuItem 的默认值，留作「没有动作」。
    public var menuTag: Int {
        Self.allCases.firstIndex(of: self)! + 1
    }

    public init?(menuTag: Int) {
        let index = menuTag - 1
        guard Self.allCases.indices.contains(index) else { return nil }
        self = Self.allCases[index]
    }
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
    /// 后台服务是否已获得辅助功能权限（快捷键菜单需要）
    public var accessibilityTrusted: Bool
    /// 快捷键菜单是否正在监听快捷键
    public var quickMenuActive: Bool
    /// 能否控制访达（快捷键菜单读取选中项需要）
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
    /// 动作 ID，目前对应 `BuiltinAction` 的 rawValue
    public var action: String
    /// 菜单是从哪里弹出来的
    public var context: MenuContext
    /// 选中项目的路径。右键空白处时通常为空
    public var paths: [String]
    /// 右键所在的文件夹，或者被右键的那个项目
    public var targetPath: String?

    public init(action: String, context: MenuContext, paths: [String], targetPath: String?) {
        self.action = action
        self.context = context
        self.paths = paths
        self.targetPath = targetPath
    }

    /// 控制命令的请求，不涉及任何文件。
    public init(command: AgentCommand) {
        self.init(action: command.rawValue, context: .items, paths: [], targetPath: nil)
    }

    /// 动作的操作对象：右键空白处或侧边栏时是所在的文件夹，其他情况是选中的项目。
    public var subjectPaths: [String] {
        switch context {
        case .container, .sidebar:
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
