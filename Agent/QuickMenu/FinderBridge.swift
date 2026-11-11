import Foundation

/// 通过 AppleScript 问访达：当前选中了哪些项目、当前在哪个文件夹。
///
/// 第一次调用时，系统会询问是否允许右手控制访达。
/// NSAppleScript 只能在主线程上用。
enum FinderBridge {
    struct Snapshot {
        /// 当前文件夹：最前面的访达窗口所在的位置，没有窗口时是桌面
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

    /// 没有权限时 AppleScript 返回的错误码（errAEEventNotPermitted）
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

        // 返回值是 {当前文件夹, {选中项目…}}，AppleScript 列表下标从 1 开始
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
