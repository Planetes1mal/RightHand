import AppKit
import RightHandKit
import SwiftUI

struct CopyPathPane: View {
    @Environment(AppModel.self) private var model
    @State private var selectedFormat: CopyFormat?
    @State private var formatToDelete: CustomCopyFormat?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            noticeRow
            HStack(alignment: .top, spacing: 16) {
                formatList.frame(width: 250)
                if let selectedFormat {
                    CopyFormatDetail(format: selectedFormat)
                        .id(selectedFormat.rawValue)
                        .frame(width: 554, alignment: .topLeading)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.top, 14)
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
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
        HStack(spacing: 8) {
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
            .frame(width: 180)
            if model.config.copyPath.notice != .off {
                Text("预览")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
                    .fixedSize()
                CopyNoticePreview(
                    style: model.config.copyPath.notice,
                    text: CopyPathExample.make(format: model.config.copyPath.defaultFormat, settings: model.config.copyPath).text
                )
            }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
        .frame(height: 24)
    }

    private var formatList: some View {
        VStack(spacing: 0) {
            List(selection: $selectedFormat) {
                Section("内置") {
                    ForEach(PathFormat.allCases, id: \.self) { format in
                        formatRow(.builtIn(format), title: format.title)
                    }
                }
                Section("自定义") {
                    ForEach(model.config.copyPath.customFormats) { format in
                        formatRow(.custom(format.id), title: format.displayName)
                    }
                    if model.config.copyPath.customFormats.isEmpty {
                        Text("还没有自定义格式。点下面的 + 新建一个。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 26)
            Divider()
            HStack(spacing: 0) {
                Button {
                    if let id = model.addCustomCopyFormat() { selectedFormat = .custom(id) }
                } label: {
                    Image(systemName: "plus").frame(width: 30, height: 24)
                }
                .accessibilityLabel("新建格式")
                Divider().frame(height: 24)
                Button {
                    if let selectedFormat, case .custom(let id) = selectedFormat {
                        formatToDelete = model.config.copyPath.customFormat(id: id)
                    }
                } label: {
                    Image(systemName: "minus").frame(width: 30, height: 24)
                }
                .accessibilityLabel("删除所选格式")
                .disabled(!canDeleteSelection)
                Divider().frame(height: 24)
                Spacer(minLength: 0)
            }
            .buttonStyle(.borderless)
            .background(.quaternary.opacity(0.45))
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
    }

    private func formatRow(_ format: CopyFormat, title: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.70)
                .allowsTightening(true)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if model.config.copyPath.defaultFormat == format { Text("默认") }
                if let shortcut = model.config.shortcuts.first(where: { $0.action == format.action }) {
                    Text(shortcut.hotKey.displayString)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize()
        }
        .frame(height: 26)
        .tag(format)
        .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8))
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
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel("提示的样子")
    }
}
