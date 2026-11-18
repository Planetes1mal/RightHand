import CoreServices
import Foundation
import RightHandKit

nonisolated enum FinderAutomation {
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
        default: return .unknown
        }
    }

    static func checkInBackground(ask: Bool) async -> AutomationPermission {
        await Task.detached { check(ask: ask) }.value
    }
}
