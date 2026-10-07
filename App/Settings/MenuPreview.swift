import RightHandKit
import SwiftUI

private enum PreviewScene: String, CaseIterable {
    case file = "文件", folder = "文件夹", multiple = "多选", container = "空白处"

    var selection: MenuSelection {
        switch self {
        case .file: MenuSelection(context: .items, itemKinds: [.file])
        case .folder: MenuSelection(context: .items, itemKinds: [.folder])
        case .multiple: MenuSelection(context: .items, itemKinds: [.file, .folder])
        case .container: MenuSelection(context: .container, itemKinds: [])
        }
    }
}

struct MenuPreview: View {
    let config: RightHandConfig
    @State private var scene = PreviewScene.file

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("预览").font(.headline)
            ViewThatFits(in: .horizontal) {
                scenePicker.pickerStyle(.segmented)
                scenePicker.pickerStyle(.menu)
            }
            .labelsHidden()
            .controlSize(.small)
            MenuPreviewEntries(entries: MenuLayout.entries(for: scene.selection, config: config), config: config)
            Text("访达自带的菜单项会排在这些项上面。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var scenePicker: some View {
        Picker("场景", selection: $scene) {
            ForEach(PreviewScene.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
    }
}

private struct MenuPreviewEntries: View {
    let entries: [MenuEntry]
    let config: RightHandConfig

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                switch entry {
                case .action(_, let title, let symbol):
                    HStack(spacing: 6) {
                        if !symbol.isEmpty { Image(systemName: symbol).frame(width: 18) }
                        Text(title)
                    }
                case .submenu(_, let title, let symbol, let children):
                    Label("\(title) ▸", systemImage: symbol)
                    MenuPreviewEntries(entries: children, config: config)
                        .padding(.leading, 24)
                        .foregroundStyle(.secondary)
                case .separator:
                    Divider()
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
