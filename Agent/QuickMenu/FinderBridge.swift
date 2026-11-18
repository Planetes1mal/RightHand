import Foundation

enum FinderBridge {
    struct Snapshot {
        var targetPath: String?
        var selectedPaths: [String]
    }

    enum BridgeError: LocalizedError {
        case notPermitted
        case scriptFailed(String)

        var errorDescription: String? {
            switch self {
            case .notPermitted: localized("没有控制访达的权限")
            case .scriptFailed(let message): message
            }
        }
    }

    private static let source = """
        with timeout of 5 seconds
            tell application "Finder"
                set targetPath to ""
                try
                    set targetPath to POSIX path of (insertion location as alias)
                end try
                set selectedPaths to {}
                repeat with anItem in (get selection)
                    set end of selectedPaths to POSIX path of (anItem as alias)
                end repeat
                return {targetPath, selectedPaths}
            end tell
        end timeout
        """

    private static let notPermittedError = -1743

    static func snapshot() throws(BridgeError) -> Snapshot {
        guard let script = NSAppleScript(source: source) else {
            throw .scriptFailed(localized("无法创建 AppleScript"))
        }

        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let number = errorInfo[NSAppleScript.errorNumber] as? Int ?? 0
            if number == notPermittedError { throw .notPermitted }
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? localized("AppleScript 错误 \(number)")
            throw .scriptFailed(message)
        }

        let targetPath = result.atIndex(1)?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        var selectedPaths: [String] = []
        if let list = result.atIndex(2), list.numberOfItems > 0 {
            for index in 1...list.numberOfItems {
                if let path = list.atIndex(index)?.stringValue {
                    selectedPaths.append(path)
                }
            }
        }
        return Snapshot(targetPath: targetPath, selectedPaths: selectedPaths)
    }
}
