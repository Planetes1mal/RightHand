import AppKit
import Observation
import RightHandKit
import SwiftUI

/// 所有录制按钮共用一个监听器，换按钮、换窗格或点别处时结束上一次录制。
@Observable
private final class HotKeyRecording {
    static let shared = HotKeyRecording()
    private(set) var activeID: UUID?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var cancellation: (() -> Void)?
    @ObservationIgnored private var hint: ((String?) -> Void)?

    func start(id: UUID, action: MenuAction?, config: RightHandConfig,
               onChange: @escaping (HotKey) -> Void, onCancel: @escaping () -> Void,
               onHint: @escaping (String?) -> Void) {
        stop(cancelled: true)
        activeID = id
        cancellation = onCancel
        hint = onHint
        onHint(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseUp, .rightMouseUp]) { [weak self] event in
            guard let self else { return event }
            if event.type != .keyDown {
                // 等本次点击的按钮动作先完成；点击另一个录制按钮时不取消新按钮。
                let previous = self.activeID
                Task { @MainActor [weak self] in
                    guard let self, self.activeID == previous else { return }
                    self.stop(cancelled: true)
                }
                return event
            }
            if event.keyCode == 0x35 {
                self.stop(cancelled: true)
                return nil
            }
            let label = HotKey.specialKeyLabel(for: event.keyCode)
                ?? (event.charactersIgnoringModifiers ?? "").uppercased()
            let candidate = HotKey(keyCode: event.keyCode,
                                   modifiers: .init(eventFlags: UInt64(event.modifierFlags.rawValue)), keyLabel: label)
            if let message = ShortcutValidation.message(for: candidate, recording: action, config: config) {
                onHint(message)
                return nil
            }
            guard !label.isEmpty else { return nil }
            self.stop(cancelled: false)
            onChange(candidate)
            return nil
        }
    }

    func stop(id: UUID? = nil, cancelled: Bool) {
        if let id, activeID != id { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        activeID = nil
        let onCancel = cancellation
        let onHint = hint
        cancellation = nil
        hint = nil
        onHint?(nil)
        if cancelled { onCancel?() }
    }
}

struct HotKeyRecorder: View {
    let hotKey: HotKey?
    var action: MenuAction? = nil
    let config: RightHandConfig
    var startAutomatically = false
    let onChange: (HotKey) -> Void
    var onCancel: () -> Void = {}
    var onHint: (String?) -> Void = { _ in }
    @State private var id = UUID()
    @State private var recording = HotKeyRecording.shared
    @State private var hovering = false

    private var isRecording: Bool { recording.activeID == id }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 9, style: .continuous) }

    var body: some View {
        Button {
            if isRecording { recording.stop(id: id, cancelled: true) }
            else { start() }
        } label: {
            label
                .padding(3)
                .background(hovering && !isRecording ? AnyShapeStyle(.quinary) : AnyShapeStyle(.clear), in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityValue(isRecording ? localized("按下快捷键…") : hotKey?.displayString ?? localized("点按录制"))
        .onAppear { if startAutomatically { start() } }
        .onDisappear { recording.stop(id: id, cancelled: true) }
    }

    @ViewBuilder private var label: some View {
        if isRecording {
            placeholder(localized("按下快捷键…"), color: .accentColor, dashed: false)
                .background(Color.accentColor.opacity(0.12), in: placeholderShape)
        } else if let hotKey {
            KeyCaps(hotKey: hotKey)
        } else {
            placeholder(localized("点按录制"), color: .secondary, dashed: true)
        }
    }

    private var placeholderShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: SettingsLayout.controlRadius, style: .continuous)
    }

    private func placeholder(_ text: String, color: Color, dashed: Bool) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .overlay {
                placeholderShape.strokeBorder(color.opacity(dashed ? 0.5 : 1),
                                              style: StrokeStyle(lineWidth: 1, dash: dashed ? [3, 3] : []))
            }
    }

    private func start() {
        recording.start(id: id, action: action, config: config,
                        onChange: onChange, onCancel: onCancel, onHint: onHint)
    }
}
