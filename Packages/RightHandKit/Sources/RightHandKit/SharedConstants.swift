import Foundation

/// 设置 App、访达扩展、后台服务三个进程共用的标识符。
///
/// 值来自各自 Info.plist 里的 `RH*` 键，由 `Config/Base.xcconfig` 里的构建设置注入。
/// 要改 Bundle ID 前缀或 Team ID，只改 xcconfig。
public enum SharedConstants {
    /// 设置 App 的 Bundle ID，也用作日志的 subsystem。
    public static var appBundleID: String { infoValue("RHAppBundleID") }

    /// 访达扩展的 Bundle ID。
    public static var extensionBundleID: String { infoValue("RHExtensionBundleID") }

    /// 后台服务的 Bundle ID，同时也是它的 launchd 标签。
    public static var agentBundleID: String { infoValue("RHAgentBundleID") }

    /// App Group ID，形如 `TEAMID.io.github.planetes1mal.RightHand`。
    public static var appGroupID: String { infoValue("RHAppGroupID") }

    /// 后台服务的 XPC 服务名。以 App Group ID 开头，沙盒里的访达扩展才能连接。
    public static var agentMachServiceName: String { infoValue("RHAgentMachService") }

    /// 后台服务在 `RightHand.app/Contents/Library/LaunchAgents/` 下的 plist 文件名。
    public static var agentPlistName: String { agentBundleID + ".plist" }

    private static func infoValue(_ key: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String, !value.isEmpty else {
            preconditionFailure("Info.plist 缺少 \(key)，检查 Config/Base.xcconfig 和对应 target 的 Info.plist")
        }
        return value
    }
}
