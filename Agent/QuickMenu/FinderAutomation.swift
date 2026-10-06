import CoreServices
import Foundation
import RightHandKit

/// 查询、请求「控制访达」的权限（隐私与安全性 → 自动化）。
///
/// 系统把后台服务发出的 Apple Event 算在主 App「右手」名下，所以用途说明
/// （NSAppleEventsUsageDescription）主 App 的 Info.plist 里也必须有；缺了的话，
/// 系统不弹授权窗口，直接拒绝。
nonisolated enum FinderAutomation {
    /// 查询权限。ask 为 true 且还没问过用户时，会弹出系统授权窗口，并一直等到用户做出选择，
    /// 所以不能在主线程上调用，用 `checkInBackground`。
    static func check(ask: Bool) -> AutomationPermission {
        let finder = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
        guard let address = finder.aeDesc else { return .unknown }
        let status = AEDeterminePermissionToAutomateTarget(
            address, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask
        )
        switch Int(status) {
        case Int(noErr): return .granted
        case errAEEventNotPermitted: return .denied
        case errAEEventWouldRequireUserConsent: return .notDetermined
        default: return .unknown // 比如访达没在运行（procNotFound）
        }
    }

    static func checkInBackground(ask: Bool) async -> AutomationPermission {
        await Task.detached { check(ask: ask) }.value
    }
}
