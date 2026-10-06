import AppKit
import SwiftUI
import RightHandKit

/// 录制快捷键的按钮：点一下进入录制状态，按下新的组合键就保存，按 Esc 取消。
struct HotKeyRecorder: View {
    let hotKey: HotKey
    let onChange: (HotKey) -> Void

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        HStack(spacing: 8) {
            if let hint {
                Text(hint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Button(isRecording ? "请按下快捷键…" : hotKey.displayString) {
                isRecording ? stopRecording() : startRecording()
            }
            .monospaced()
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        hint = "按 Esc 取消"
        isRecording = true
        // 录制期间吞掉所有按键，免得触发 App 里的其他快捷键
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            record(event)
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        if event.keyCode == 0x35 { // Esc
            stopRecording()
            return
        }
        let label = HotKey.specialKeyLabel(for: event.keyCode)
            ?? (event.charactersIgnoringModifiers ?? "").uppercased()
        let candidate = HotKey(
            keyCode: event.keyCode,
            modifiers: HotKey.Modifiers(eventFlags: UInt64(event.modifierFlags.rawValue)),
            keyLabel: label
        )
        guard candidate.isValid, !label.isEmpty else {
            hint = "需要包含 ⌃、⌥ 或 ⌘"
            NSSound.beep()
            return
        }
        onChange(candidate)
        stopRecording()
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        isRecording = false
        hint = nil
    }
}
