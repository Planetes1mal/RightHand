import AppKit
import RightHandKit
import SwiftUI

enum RowStatus {
    case ok(String)
    case attention(String)

    var text: String {
        switch self {
        case .ok(let text), .attention(let text): text
        }
    }

    var isOK: Bool {
        if case .ok = self { true } else { false }
    }
}

/// 一行状态：左边是名称和当前状态，右边是操作按钮。
struct StatusRow<Accessory: View>: View {
    let title: String
    let symbol: String
    let status: RowStatus
    @ViewBuilder let accessory: Accessory

    var body: some View {
        LabeledContent {
            accessory
        } label: {
            Label {
                Text(title)
                HStack(spacing: 4) {
                    Image(systemName: status.isOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(status.isOK ? .green : .orange)
                    Text(status.text)
                }
            } icon: {
                Image(systemName: symbol)
            }
        }
    }
}

/// 固定窗格中的分组底色；分隔线由内容决定。
struct PaneGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 14)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct StatusValue: View {
    let status: RowStatus
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: status.isOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(status.isOK ? .green : .orange)
            Text(status.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
    }
}

/// 一次点击只调用一次编辑操作，三态完全由菜单数据决定。
struct MenuCheckbox: NSViewRepresentable {
    let state: MenuCheckState
    let label: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(checkboxWithTitle: "", target: context.coordinator, action: #selector(Coordinator.clicked))
        button.allowsMixedState = true
        button.controlSize = .small
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        button.isEnabled = isEnabled
        button.setAccessibilityLabel(label)
        button.state = switch state {
        case .off: .off
        case .mixed: .mixed
        case .on: .on
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func clicked() { action() }
    }
}
