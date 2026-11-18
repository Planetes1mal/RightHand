import Foundation

public enum SharedConstants {
    public static var appBundleID: String { infoValue("RHAppBundleID") }

    public static var extensionBundleID: String { infoValue("RHExtensionBundleID") }

    public static var agentBundleID: String { infoValue("RHAgentBundleID") }

    public static var appGroupID: String { infoValue("RHAppGroupID") }

    public static var agentMachServiceName: String { infoValue("RHAgentMachService") }

    public static var agentPlistName: String { agentBundleID + ".plist" }

    private static func infoValue(_ key: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String, !value.isEmpty else {
            preconditionFailure("Info.plist 缺少 \(key)，检查 Config/Base.xcconfig 和对应 target 的 Info.plist")
        }
        return value
    }
}
