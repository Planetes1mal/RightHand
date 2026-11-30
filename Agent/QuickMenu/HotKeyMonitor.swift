import AppKit
import ApplicationServices
import OSLog
import RightHandKit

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
    private let fileCut = FinderFileCut()
    private(set) var cutPasteEnabled = false
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private(set) var bindings: [Binding]

    init(bindings: [Binding], onTrigger: @escaping @MainActor (Target) -> Void) {
        self.bindings = bindings
        self.onTrigger = onTrigger
    }

    var isRunning: Bool { tap != nil }

    func update(bindings: [Binding], cutPasteEnabled: Bool) {
        if !cutPasteEnabled { fileCut.cancel() }
        self.cutPasteEnabled = cutPasteEnabled
        self.bindings = bindings
        let summary = bindings.map { "\($0.target.logName)：\($0.hotKey.displayString)" }.joined(separator: "，")
        logger.info("更新快捷键监听：\(bindings.count) 项，\(summary, privacy: .public)")
    }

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
        fileCut.cancel()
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

    fileprivate func handle(type: CGEventType, code: Int64, flags: UInt64, isRepeat: Bool) -> FinderKeyDisposition {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return .pass
        case .keyDown:
            guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.apple.finder" else { return .pass }
            let keyCode = UInt16(truncatingIfNeeded: code)
            guard let binding = bindings.first(where: { $0.hotKey.matches(keyCode: keyCode, eventFlags: flags) }) else {
                return cutPasteEnabled ? fileCut.handle(code: code, flags: flags, isRepeat: isRepeat, finderPID: app.processIdentifier) : .pass
            }
            if !isRepeat {
                Task { @MainActor [onTrigger, target = binding.target] in onTrigger(target) }
            }
            return .consume
        default:
            return .pass
        }
    }
}

nonisolated private func hotKeyTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<HotKeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    let flags = event.flags.rawValue
    let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
    let action = MainActor.assumeIsolated {
        monitor.handle(type: type, code: code, flags: flags, isRepeat: isRepeat)
    }
    switch action {
    case .consume: return nil
    case .move: event.flags.insert(.maskAlternate)
    case .pass: break
    }
    return Unmanaged.passUnretained(event)
}
