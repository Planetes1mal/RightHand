import Foundation
import Security

/// XPC 两端互相校验代码签名用的工具。
///
/// 后台服务可能拥有完全磁盘访问权限，如果谁都能调用它，别的程序就能借它绕过系统的权限保护。
/// 所以后台服务只接受同一个团队签名的设置 App 和访达扩展；客户端也反过来校验后台服务。
public enum CodeSigning {
    /// 当前进程签名里的 Team ID。未签名或 ad-hoc 签名时为 nil。
    public static let currentTeamID: String? = readCurrentTeamID()

    /// 生成代码签名要求：对方必须由同一个团队签名，并且 Bundle ID 是给定的几个之一。
    /// 当前进程没有 Team ID（比如未签名的调试构建）时返回 nil，表示不做校验。
    public static func peerRequirement(identifiers: [String]) -> String? {
        guard let currentTeamID else { return nil }
        return requirement(teamID: currentTeamID, identifiers: identifiers)
    }

    static func requirement(teamID: String, identifiers: [String]) -> String {
        let identifierClause = identifiers
            .map { "identifier \"\($0)\"" }
            .joined(separator: " or ")
        return "anchor apple generic and certificate leaf[subject.OU] = \"\(teamID)\" and (\(identifierClause))"
    }

    private static func readCurrentTeamID() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }

        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess,
              let info = info as? [String: Any]
        else { return nil }

        return info[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
