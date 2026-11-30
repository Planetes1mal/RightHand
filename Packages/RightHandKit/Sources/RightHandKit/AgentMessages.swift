import Foundation

public enum MenuContext: String, Codable, Sendable {
    case items
    case container
    case sidebar
    case toolbar
}

public enum AgentCommand: String, Codable, Sendable, CaseIterable {
    case status = "agent.status"
    case reloadConfig = "agent.reloadConfig"
    case requestAccessibility = "agent.requestAccessibility"
    case requestFinderAutomation = "agent.requestFinderAutomation"
    case showFinderQuickGo = "agent.finder.quickGo"
    case reopenFinderFolder = "agent.finder.reopen"
    case captureFinderWindowFrame = "agent.finder.captureFrame"
}

public enum AutomationPermission: String, Codable, Sendable {
    case granted
    case denied
    case notDetermined
    case unknown
}

public struct AgentRuntimeStatus: Codable, Sendable, Equatable {
    public var accessibilityTrusted: Bool
    public var quickMenuActive: Bool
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

public struct AgentRequest: Codable, Sendable, Equatable {
    public var action: String
    public var context: MenuContext
    public var paths: [String]
    public var targetPath: String?
    public var destinationPath: String?

    public init(action: String, context: MenuContext, paths: [String], targetPath: String?, destinationPath: String? = nil) {
        self.action = action
        self.context = context
        self.paths = paths
        self.targetPath = targetPath
        self.destinationPath = destinationPath
    }

    public init(command: AgentCommand) {
        self.init(action: command.rawValue, context: .items, paths: [], targetPath: nil)
    }

    public var subjectPaths: [String] {
        switch context {
        case .sidebar:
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

public struct AgentResponse: Codable, Sendable, Equatable {
    public var ok: Bool
    public var message: String?
    public var status: AgentRuntimeStatus?

    public var windowFrame: FinderWindowFrame?

    public init(ok: Bool, message: String? = nil, status: AgentRuntimeStatus? = nil, windowFrame: FinderWindowFrame? = nil) {
        self.windowFrame = windowFrame
        self.ok = ok
        self.message = message
        self.status = status
    }

    public static let success = AgentResponse(ok: true)

    public static func failure(_ message: String) -> AgentResponse {
        AgentResponse(ok: false, message: message)
    }
}
