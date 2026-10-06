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

    public init(ok: Bool, message: String? = nil) {
        self.ok = ok
        self.message = message
    }

    public static let success = AgentResponse(ok: true)

    public static func failure(_ message: String) -> AgentResponse {
        AgentResponse(ok: false, message: message)
    }
}
