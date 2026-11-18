import Foundation
import Security

public enum CodeSigning {
    public static let currentTeamID: String? = readCurrentTeamID()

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
