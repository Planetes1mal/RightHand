import AppKit
import RightHandKit
import SwiftUI

/// 预览里被点到的菜单项。
enum MenuPreviewTarget {
    case action(MenuAction)
    /// 内置分组、自建分组，或带子菜单的动作（移动到、复制到）的 ID。
    case group(String)
}

/// 只绘制 MenuLayout 的结果，不在预览里另写可见性规则。
struct MenuPreview: View {
    let config: RightHandConfig
    let scene: MenuScene?
    let selection: MenuPosition?
    let items: [MenuItemConfig]
    /// 点预览里的一项，在左边列表里选中它。
    var onSelect: (MenuPreviewTarget) -> Void = { _ in }
    @State private var commonPreviewScene = MenuScene.file
    @Environment(\.colorScheme) private var colorScheme

    private static let menuPadding: CGFloat = 5
    private static let rowHeight: CGFloat = 22
    private static let separatorHeight: CGFloat = 9

    private var inheritedScenes: [MenuScene] { MenuScene.allCases.filter { config.menu.scenes[$0] == nil } }
    private var effectiveScene: MenuScene? {
        if let scene { return scene }
        return inheritedScenes.contains(commonPreviewScene) ? commonPreviewScene : inheritedScenes.first
    }

    var body: some View {
        if let effectiveScene {
            VStack(alignment: .leading, spacing: 0) {
                heading(effectiveScene)
                    .padding(.horizontal, 16)
                let entries = MenuLayout.entries(for: effectiveScene.selection, config: config)
                GeometryReader { geometry in
                    let group = selectedGroup(in: entries)
                    let mainWidth = menuWidth(entries, minimum: 188)
                    let childWidth = group.map { menuWidth($0.children, minimum: 168) } ?? 0
                    let childHeight = group.map { menuHeight($0.children) } ?? 0
                    // 访达自带的两行加一条分隔线之后，才是右手的菜单项。
                    let headerHeight = Self.rowHeight * 2 + Self.separatorHeight
                    let groupY = group.map { headerHeight + offset(of: $0.index, in: entries) } ?? 0
                    let childY = max(0, min(groupY, geometry.size.height - childHeight - 40))
                    ScrollView([.horizontal, .vertical]) {
                        HStack(alignment: .top, spacing: 2) {
                            sampleMenu(entries: entries, width: mainWidth, finderHeader: true, highlightedGroup: group?.id)
                            if let group {
                                sampleMenu(entries: group.children, width: childWidth, finderHeader: false, highlightedGroup: nil)
                                    .padding(.top, childY)
                                    .transition(.opacity)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 16)
                        .padding(.bottom, 24)
                        .frame(minWidth: geometry.size.width, minHeight: geometry.size.height, alignment: .topLeading)
                        .animation(SettingsLayout.motion, value: group?.id)
                    }
                    .scrollIndicators(.never)
                }
            }
            .padding(.top, 14)
        } else {
            Text("所有场景均已单独设置")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func heading(_ effectiveScene: MenuScene) -> some View {
        HStack(spacing: 8) {
            Text("预览").font(.headline)
            Spacer(minLength: 8)
            if scene == nil, inheritedScenes.count > 1 {
                let picker = Picker("预览场景", selection: Binding(
                    get: { effectiveScene }, set: { commonPreviewScene = $0 }
                )) {
                    ForEach(inheritedScenes, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .controlSize(.small)
                // 场景名在别的语言里更长：分段放不下时改用下拉。
                ViewThatFits(in: .horizontal) {
                    picker.pickerStyle(.segmented).fixedSize()
                    picker.pickerStyle(.menu).fixedSize()
                }
            } else {
                Text(effectiveScene.title).font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(height: 22)
    }

    private func sampleMenu(entries: [MenuEntry], width: CGFloat, finderHeader: Bool, highlightedGroup: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            if finderHeader {
                // 访达自己的菜单项，只为交代右手的菜单项出现在哪里。
                Group {
                    Text(effectiveScene == .container ? "新建文件夹" : "打开")
                    Text(effectiveScene == .container ? "显示查看选项" : "显示简介")
                }
                .font(.system(size: 13))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 9)
                .frame(height: Self.rowHeight)
                separator
            }
            if entries.isEmpty {
                Text("没有可显示的菜单项")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(8)
            } else {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                    switch entry {
                    case .separator:
                        separator
                    case .action(let action, let title, let symbol):
                        previewRow(title: title, symbol: symbol, isGroup: false,
                                   highlighted: action == selectedAction && (!finderHeader || selection?.child == nil))
                            .onTapGesture { onSelect(.action(action)) }
                    case .destination(let operation, _, let title, let symbol):
                        previewRow(title: title, symbol: symbol, isGroup: false, highlighted: false)
                            .onTapGesture { onSelect(.action(.transfer(operation))) }
                    case .submenu(let id, let title, let symbol, _):
                        previewRow(title: title, symbol: symbol, isGroup: true, highlighted: id == highlightedGroup)
                            .onTapGesture { onSelect(.group(id)) }
                    }
                }
            }
        }
        .padding(Self.menuPadding)
        .frame(width: width, alignment: .leading)
        .background(colorScheme == .dark ? Color(white: 0.19) : Color.white, in: shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.22 : 0.10), lineWidth: 0.5))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.16), radius: 10, y: 5)
        .shadow(color: .black.opacity(0.08), radius: 1, y: 0.5)
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.10))
            .frame(height: 1)
            .padding(.horizontal, 9)
            .frame(height: Self.separatorHeight)
    }

    private func previewRow(title: String, symbol: String, isGroup: Bool, highlighted: Bool) -> some View {
        HStack(spacing: 6) {
            if !symbol.isEmpty { Image(systemName: symbol).font(.system(size: 12)).frame(width: 16) }
            Text(title).fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 8)
            if isGroup {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(highlighted ? Color.white : Color.primary)
        .padding(.horizontal, 9)
        .frame(height: Self.rowHeight)
        .background(highlighted ? Color.accentColor : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityAddTraits(.isButton)
    }

    private var selectedAction: MenuAction? {
        guard let selection, let item = MenuEditing.item(at: selection, in: items), case .action(let action) = item.kind else { return nil }
        return action
    }

    private func selectedGroup(in entries: [MenuEntry]) -> (id: String, index: Int, children: [MenuEntry])? {
        guard let selection, let selected = MenuEditing.item(at: selection, in: items) else { return nil }
        let dynamicGroupID: String?
        if case .action(.transfer(let operation)) = selected.kind { dynamicGroupID = MenuAction.transfer(operation).id }
        else { dynamicGroupID = nil }
        let groupID = selection.child == nil ? (selected.groupID ?? dynamicGroupID) : items[selection.topLevel].groupID
        guard let groupID else { return nil }
        for (index, entry) in entries.enumerated() {
            if case .submenu(let id, _, _, let children) = entry, id == groupID {
                // 子项在该场景下消失时，父组也不因这次选择而高亮。
                if selection.child != nil {
                    guard let action = selectedAction, children.contains(where: {
                        if case .action(let candidate, _, _) = $0 { return candidate == action }
                        if case .submenu(let id, _, _, _) = $0 { return id == action.id }
                        return false
                    }) else { return nil }
                }
                return (id, index, children)
            }
        }
        return nil
    }

    private func menuWidth(_ entries: [MenuEntry], minimum: CGFloat) -> CGFloat {
        let widths = entries.map { entry -> CGFloat in
            let title: String
            let symbol: String
            let extra: CGFloat
            switch entry {
            case .action(_, let value, let icon): (title, symbol, extra) = (value, icon, 0)
            case .destination(_, _, let value, let icon): (title, symbol, extra) = (value, icon, 0)
            case .submenu(_, let value, let icon, _): (title, symbol, extra) = (value, icon, 18)
            case .separator: return 0
            }
            // 左右留白、行内边距，加上图标列和分组箭头的宽度。
            return (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width
                + (symbol.isEmpty ? 0 : 22) + 2 * (Self.menuPadding + 9) + 8 + extra
        }
        return max(minimum, widths.max() ?? 0)
    }

    private func menuHeight(_ entries: [MenuEntry]) -> CGFloat {
        2 * Self.menuPadding + offset(of: entries.count, in: entries)
    }

    private func offset(of index: Int, in entries: [MenuEntry]) -> CGFloat {
        entries.prefix(index).reduce(CGFloat(0)) { $0 + ($1 == .separator ? Self.separatorHeight : Self.rowHeight) }
    }
}
