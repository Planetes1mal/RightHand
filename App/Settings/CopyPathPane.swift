import AppKit
import RightHandKit
import SwiftUI

struct CopyPathPane: View {
    @Environment(AppModel.self) private var model
    @State private var selectedFormat: CopyFormat?
    @State private var formatToDelete: CustomCopyFormat?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            noticeRow
            HStack(alignment: .top, spacing: 20) {
                formatList.frame(width: 264)
                if let selectedFormat {
                    CopyFormatDetail(format: selectedFormat)
                        .id(selectedFormat.rawValue)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(SettingsLayout.inset)
        .onAppear { selectedFormat = model.config.copyPath.defaultFormat }
        .onChange(of: model.config.copyPath.customFormats.map(\.id)) { _, ids in
            if let selectedFormat, case .custom(let id) = selectedFormat, !ids.contains(id) {
                self.selectedFormat = model.config.copyPath.defaultFormat
            }
        }
        .alert("删除「\(formatToDelete?.displayName ?? "")」？", isPresented: Binding(
            get: { formatToDelete != nil },
            set: { if !$0 { formatToDelete = nil } }
        ), presenting: formatToDelete) { format in
            Button("取消", role: .cancel) {}
            Button("删除格式", role: .destructive) {
                if model.deleteCustomCopyFormat(format.id) {
                    selectedFormat = model.config.copyPath.defaultFormat
                }
            }
        } message: { _ in
            Text("菜单里的这一项和它的快捷键也会一起去掉。")
        }
    }

    private var noticeRow: some View {
        HStack(spacing: 12) {
            Text("复制后提示").fixedSize()
            Picker("复制后提示", selection: Binding(
                get: { model.config.copyPath.notice },
                set: { model.setCopyNotice($0) }
            )) {
                Text("显示复制的内容").tag(CopyNoticeStyle.content)
                Text("只显示「已复制」").tag(CopyNoticeStyle.short)
                Text("不显示").tag(CopyNoticeStyle.off)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 180, alignment: .leading)
            Spacer(minLength: 20)
            if model.config.copyPath.notice != .off {
                CopyNoticePreview(
                    style: model.config.copyPath.notice,
                    text: CopyPathExample.make(format: model.config.copyPath.defaultFormat, settings: model.config.copyPath).text
                )
                .frame(maxWidth: 480, alignment: .trailing)
            }
        }
        .controlSize(.small)
        .frame(height: 40)
    }

    private var formatList: some View {
        VStack(spacing: 0) {
            List(selection: $selectedFormat) {
                Section("内置") {
                    ForEach(PathFormat.allCases, id: \.self) { format in
                        formatRow(.builtIn(format), title: format.title)
                    }
                }
                if !model.config.copyPath.customFormats.isEmpty {
                    Section("自定义") {
                        ForEach(model.config.copyPath.customFormats) { format in
                            formatRow(.custom(format.id), title: format.displayName)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 30)
            Divider()
            HStack(spacing: 8) {
                Button {
                    if let id = model.addCustomCopyFormat() { selectedFormat = .custom(id) }
                } label: {
                    Label("新建格式", systemImage: "plus")
                }
                .accessibilityLabel("新建格式")
                Spacer(minLength: 0)
                Button {
                    if let selectedFormat, case .custom(let id) = selectedFormat {
                        formatToDelete = model.config.copyPath.customFormat(id: id)
                    }
                } label: {
                    Image(systemName: "minus").frame(width: 24, height: 24)
                }
                .accessibilityLabel("删除所选格式")
                .help("删除所选格式")
                .disabled(!canDeleteSelection)
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .padding(.horizontal, 12)
            .frame(height: 38)
        }
        .settingsSurface()
    }

    private func formatRow(_ format: CopyFormat, title: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .lineLimit(1)
                .allowsTightening(true)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if model.config.copyPath.defaultFormat == format {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11))
                        .accessibilityLabel("默认格式")
                        .help("默认格式")
                }
                if let shortcut = model.config.shortcuts.first(where: { $0.action == format.action }) {
                    Text(shortcut.hotKey.displayString)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize()
        }
        .frame(height: 30)
        .tag(format)
        .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 6))
        .listRowSeparator(.hidden)
    }

    private var canDeleteSelection: Bool {
        if let selectedFormat, case .custom = selectedFormat { true } else { false }
    }
}

private struct CopyNoticePreview: View {
    let style: CopyNoticeStyle
    let text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text("已复制").bold().fixedSize()
            if style == .content {
                Text(text.components(separatedBy: "\n").first ?? "")
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .font(.callout)
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(.black.opacity(0.86), in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        .accessibilityLabel("提示的样子")
    }
}
