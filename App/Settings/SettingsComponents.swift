import AppKit
import RightHandKit
import SwiftUI

enum SettingsLayout {
    /// 侧边栏右边内容区的大小，所有窗格一样大。
    static let width: CGFloat = 790
    static let height: CGFloat = 600
    static let sidebarWidth: CGFloat = 190
    static let inset: CGFloat = 24
    static let formWidth: CGFloat = 640
    static let groupRadius: CGFloat = 12
    static let controlRadius: CGFloat = 6
    /// 展开、出现这类由操作引起的变化共用一个时长。
    static let motion = Animation.smooth(duration: 0.2)
}

/// 窗口底色和控件底色在系统里是同一个颜色，分组靠一层很浅的底色和细边区分。
private struct SettingsSurface: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: SettingsLayout.groupRadius, style: .continuous)
        content
            .background(.quinary, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5) }
    }
}

extension View {
    func settingsSurface() -> some View { modifier(SettingsSurface()) }
}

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
            .padding(.horizontal, 16)
            .settingsSurface()
    }
}

/// 分组上方的标题。
struct SectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.headline)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 强调色浅底上的图标，用在详情标题和「关于」。
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .medium))
            .foregroundStyle(Color.accentColor)
            .frame(width: size, height: size)
            .background(Color.accentColor.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// 行内提醒。颜色只落在图标和底色上，文字保持正文颜色，深浅模式下都读得清。
struct InlineNote: View {
    enum Tone { case warning, prompt }
    let text: String
    var tone = Tone.warning
    var compact = false

    private var color: Color { tone == .warning ? .orange : .accentColor }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: tone == .warning ? "exclamationmark.triangle.fill" : "keyboard")
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(compact ? .caption : .callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 4 : 7)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// 快捷键按键帽：每个键一格。
struct KeyCaps: View {
    let hotKey: HotKey

    private var keys: [String] {
        var keys: [String] = []
        if hotKey.modifiers.contains(.control) { keys.append("⌃") }
        if hotKey.modifiers.contains(.option) { keys.append("⌥") }
        if hotKey.modifiers.contains(.shift) { keys.append("⇧") }
        if hotKey.modifiers.contains(.command) { keys.append("⌘") }
        return keys + [hotKey.keyLabel]
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 12, weight: .medium))
                    .frame(minWidth: 12)
                    .padding(.horizontal, 5)
                    .frame(height: 22)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: SettingsLayout.controlRadius, style: .continuous))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hotKey.displayString)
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
        button.imagePosition = .imageOnly
        return button
    }

    /// 按钮按自己的大小排版。给它比方框还窄的宽度时，方框左边会被裁掉一截。
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSButton, context: Context) -> CGSize? {
        nsView.fittingSize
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
