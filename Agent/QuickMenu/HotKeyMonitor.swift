import AppKit
import ApplicationServices
import OSLog
import RightHandKit

/// 用事件监听（CGEventTap）捕获快捷键。
///
/// macOS 27 SDK 已经去掉了 `RegisterEventHotKey` 的声明，事件监听是剩下唯一公开的做法，
/// 代价是需要辅助功能权限：没有权限时创建监听会失败。
/// 只在访达位于前台时拦截快捷键，其他 App 里按同样的键不受影响。
/// 只读取键码和修饰键，不记录任何按键内容。
final class HotKeyMonitor {
    enum Target: Sendable {
        case quickMenu
        case copy(MenuAction)

        var logName: String {
            switch self {
            case .quickMenu: "呼出右手菜单"
            case .copy(let action): action.id
            }
        }
    }

    struct Binding: Sendable {
        let target: Target
        let hotKey: HotKey
    }

    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "HotKey")
    private let onTrigger: @MainActor (Target) -> Void
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private(set) var bindings: [Binding]

    init(bindings: [Binding], onTrigger: @escaping @MainActor (Target) -> Void) {
        self.bindings = bindings
        self.onTrigger = onTrigger
    }

    var isRunning: Bool { tap != nil }

    func update(bindings: [Binding]) {
        self.bindings = bindings
        let summary = bindings.map { "\($0.target.logName)：\($0.hotKey.displayString)" }.joined(separator: "，")
        logger.info("更新快捷键监听：\(bindings.count) 项，\(summary, privacy: .public)")
    }

    /// 开始监听。没有辅助功能权限时返回 false。
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        guard AXIsProcessTrusted() else { return false }

        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: hotKeyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            logger.error("创建事件监听失败")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        runLoopSource = source
        logger.info("快捷键监听已启动：\(self.bindings.count) 项")
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
    }

    /// 处理一个事件（在主线程上调用）。返回 true 表示这个按键被我们用掉了，不再传给访达。
    fileprivate func handle(type: CGEventType, keyCode: UInt16, flags: UInt64, isRepeat: Bool) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // 系统嫌回调太慢时会暂停监听，重新打开
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        case .keyDown:
            guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
                  let binding = bindings.first(where: { $0.hotKey.matches(keyCode: keyCode, eventFlags: flags) })
            else { return false }
            if !isRepeat {
                // 回调里要尽快返回，弹菜单或复制都放到下一轮。
                Task { @MainActor [onTrigger, target = binding.target] in onTrigger(target) }
            }
            return true
        default:
            return false
        }
    }
}

/// CGEventTap 的 C 回调。不能捕获上下文，通过 userInfo 找回 HotKeyMonitor。
/// 监听挂在主线程的 RunLoop 上，所以回调一定在主线程。
nonisolated private func hotKeyTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<HotKeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
    let flags = event.flags.rawValue
    let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    let consumed = MainActor.assumeIsolated {
        monitor.handle(type: type, keyCode: keyCode, flags: flags, isRepeat: isRepeat)
    }
    return consumed ? nil : Unmanaged.passUnretained(event)
}
