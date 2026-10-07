import AppKit
import RightHandKit
import SwiftUI

/// 只绘制 MenuLayout 的结果，不在预览里另写可见性规则。
struct MenuPreview: View {
    let config: RightHandConfig
    let scene: MenuScene?
    let selection: MenuPosition?
    let items: [MenuItemConfig]
    @State private var commonPreviewScene = MenuScene.file

    private var inheritedScenes: [MenuScene] { MenuScene.allCases.filter { config.menu.scenes[$0] == nil } }
    private var effectiveScene: MenuScene? {
        if let scene { return scene }
        return inheritedScenes.contains(commonPreviewScene) ? commonPreviewScene : inheritedScenes.first
    }

    var body: some View {
        if let effectiveScene {
            VStack(alignment: .leading, spacing: 8) {
                heading(effectiveScene)
                let entries = MenuLayout.entries(for: effectiveScene.selection, config: config)
                GeometryReader { geometry in
                    let group = selectedGroup(in: entries)
                    let mainWidth = menuWidth(entries, minimum: 172)
                    let childWidth = group.map { menuWidth($0.children, minimum: 160) } ?? 0
                    let childHeight = group.map { menuHeight($0.children) } ?? 0
                    let groupY = group.map { 38 + offset(of: $0.index, in: entries) } ?? 0
                    let childY = max(0, min(groupY, geometry.size.height - childHeight))
                    ScrollView([.horizontal, .vertical]) {
                        HStack(alignment: .top, spacing: 8) {
                            sampleMenu(entries: entries, width: mainWidth, finderHeader: true, highlightedGroup: group?.id)
                            if let group {
                                sampleMenu(entries: group.children, width: childWidth, finderHeader: false, highlightedGroup: nil)
                                    .padding(.top, childY)
                            }
                        }
                        .padding(2)
                        .frame(minWidth: max(0, geometry.size.width - 4), minHeight: max(0, geometry.size.height - 4), alignment: .topLeading)
                    }
                }
                Text("灰条是访达自带的菜单项，右手的菜单项排在它们下面。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
        } else {
            Text("每个场景都单独设置了菜单，通用菜单现在用不到。")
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
            if scene == nil, inheritedScenes.count > 1 {
                Text("看通用菜单在这个场景下的样子：")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("预览场景", selection: Binding(
                    get: { effectiveScene }, set: { commonPreviewScene = $0 }
                )) {
                    ForEach(inheritedScenes, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.mini)
            } else {
                Text(sceneDescription(effectiveScene)).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
        .frame(height: 22)
    }

    private func sampleMenu(entries: [MenuEntry], width: CGFloat, finderHeader: Bool, highlightedGroup: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if finderHeader {
                VStack(alignment: .leading, spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(.quaternary).frame(width: 62, height: 5)
                    RoundedRectangle(cornerRadius: 2).fill(.quaternary).frame(width: 42, height: 5)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                Divider().padding(.vertical, 4)
            }
            if entries.isEmpty {
                Text("这个场景下右手没有要显示的菜单项。")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(8)
            } else {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                    switch entry {
                    case .separator:
                        Divider().padding(.vertical, 4).padding(.horizontal, 5)
                    case .action(let action, let title, let symbol):
                        previewRow(title: title, symbol: symbol, isGroup: false,
                                   highlighted: action == selectedAction && (!finderHeader || selection?.child == nil))
                    case .submenu(let id, let title, let symbol, _):
                        previewRow(title: title, symbol: symbol, isGroup: true, highlighted: id == highlightedGroup)
                    }
                }
            }
        }
        .padding(4)
        .frame(width: width, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
    }

    private func previewRow(title: String, symbol: String, isGroup: Bool, highlighted: Bool) -> some View {
        HStack(spacing: 5) {
            if !symbol.isEmpty { Image(systemName: symbol).frame(width: 15) }
            Text(title).fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 3)
            if isGroup { Text("›").font(.system(size: 16)) }
        }
        .font(.system(size: 12))
        .foregroundStyle(highlighted ? Color.white : Color.primary)
        .padding(.horizontal, 7)
        .frame(height: 22)
        .background(highlighted ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 4))
    }

    private var selectedAction: MenuAction? {
        guard let selection, let item = MenuEditing.item(at: selection, in: items), case .action(let action) = item.kind else { return nil }
        return action
    }

    private func selectedGroup(in entries: [MenuEntry]) -> (id: String, index: Int, children: [MenuEntry])? {
        guard let selection, let selected = MenuEditing.item(at: selection, in: items) else { return nil }
        let groupID = selection.child == nil ? selected.groupID : items[selection.topLevel].groupID
        guard let groupID else { return nil }
        for (index, entry) in entries.enumerated() {
            if case .submenu(let id, _, _, let children) = entry, id == groupID {
                // 子项在该场景下消失时，父组也不因这次选择而高亮。
                if selection.child != nil {
                    guard let action = selectedAction, children.contains(where: {
                        if case .action(let candidate, _, _) = $0 { return candidate == action }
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
            case .submenu(_, let value, let icon, _): (title, symbol, extra) = (value, icon, 15)
            case .separator: return 0
            }
            return (title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width
                + (symbol.isEmpty ? 0 : 20) + 25 + extra
        }
        return max(minimum, widths.max() ?? 0)
    }

    private func menuHeight(_ entries: [MenuEntry]) -> CGFloat { 8 + offset(of: entries.count, in: entries) }
    private func offset(of index: Int, in entries: [MenuEntry]) -> CGFloat {
        entries.prefix(index).reduce(CGFloat(0)) { $0 + ($1 == .separator ? 9 : 22) }
    }
    private func sceneDescription(_ scene: MenuScene) -> String {
        switch scene {
        case .file: "右键单个文件时"
        case .folder: "右键单个文件夹时"
        case .multiple: "选中多个项目再右键时"
        case .container: "在窗口空白处右键时"
        }
    }
}
