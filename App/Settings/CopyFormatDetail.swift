import AppKit
import RightHandKit
import SwiftUI

struct CopyFormatDetail: View {
    @Environment(AppModel.self) private var model
    let format: CopyFormat
    @State private var nameText = ""
    @State private var templateText = ""
    @State private var templateSelection: TextSelection?
    @State private var lastTemplateSelection: TextSelection?
    @State private var shortcutHint: String?
    @FocusState private var focusedField: Field?

    private enum Field { case name, template }

    private var customFormat: CustomCopyFormat? {
        if case .custom(let id) = format { model.config.copyPath.customFormat(id: id) } else { nil }
    }

    private var name: String {
        switch format {
        case .builtIn(let builtIn): builtIn.title
        case .custom: customFormat?.displayName ?? localized("未命名格式")
        }
    }

    private var shortcut: FormatShortcut? {
        model.config.shortcuts.first { $0.action == format.action }
    }

    private var example: CopyPathExample {
        CopyPathExample.make(format: format, settings: model.config.copyPath)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    Text(name)
                        .font(.system(size: 17, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    defaultControl
                }
                .frame(minHeight: 32)
                resultPreview
                PaneGroup {
                    if customFormat != nil || format == .builtIn(.relativePath) {
                        formatFields
                        Divider()
                    }
                    shortcutRow
                }
                if let shortcutHint {
                    InlineNote(text: shortcutHint)
                }
                if customFormat?.template.isEmpty == true {
                    InlineNote(text: localized("模板为空，这个格式不会出现在菜单里。"))
                }
            }
            .padding(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            nameText = customFormat?.name ?? ""
            templateText = customFormat?.template ?? ""
            rememberEndOfTemplate()
        }
        .onChange(of: customFormat?.name) { _, value in
            if focusedField != .name { nameText = value ?? "" }
        }
        .onChange(of: customFormat?.template) { _, value in
            let text = value ?? ""
            if focusedField != .template, templateText != text {
                templateText = text
                rememberEndOfTemplate()
            }
        }
    }

    private var resultPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc")
                    .frame(width: 16)
                Text("~/Projects/RightHand/docs/设计.md")
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
            }
            .foregroundStyle(.secondary)
            .accessibilityLabel("示例文件：~/Projects/RightHand/docs/设计.md")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(example.text.isEmpty ? "—" : example.text)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("复制结果：\(example.text)")
            }
            if let note = example.note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 24)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSurface()
        .help("多选项目时，每个项目复制成一行。")
    }

    @ViewBuilder private var formatFields: some View {
        switch format {
        case .custom(let id):
            CopySettingRow(localized("名称")) {
                TextField("名称", text: Binding(
                    get: { nameText },
                    set: { value in
                        nameText = value
                        model.updateCustomCopyFormat(id, name: value)
                    }
                ))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .name)
            }
            Divider()
            CopySettingRow(localized("模板")) {
                TextField("模板", text: Binding(
                    get: { templateText },
                    set: { value in
                        templateText = value
                        model.updateCustomCopyFormat(id, template: value)
                    }
                ), selection: Binding(
                    get: { templateSelection },
                    set: { selection in
                        templateSelection = selection
                        // 弹出插入菜单可能让选区暂时变成 nil，仍保留最后的光标位置。
                        if let selection { lastTemplateSelection = selection }
                    }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.system(.callout, design: .monospaced))
                .autocorrectionDisabled()
                .focused($focusedField, equals: .template)
                Menu("插入") {
                    ForEach(Self.variables, id: \.token) { variable in
                        Button {
                            insert(variable.token, for: id)
                        } label: {
                            HStack {
                                Text(localized(variable.title))
                                Text(variable.token)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .fixedSize()
            }
        case .builtIn(let builtIn):
            if builtIn == .relativePath {
                relativeBaseRow
                Divider()
                CopySettingRow(localized("找不到时")) {
                    Picker("找不到时", selection: Binding(
                        get: { model.config.copyPath.relativePath.fallback },
                        set: { model.setRelativePathFallback($0) }
                    )) {
                        Text("复制完整路径").tag(RelativePathFallback.fullPath)
                        Text("复制 ~ 开头的路径").tag(RelativePathFallback.tildePath)
                        Text("不复制，提示原因").tag(RelativePathFallback.skip)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 190, alignment: .leading)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var relativeBaseRow: some View {
        CopySettingRow(localized("起始位置"), alignment: .top) {
            Picker("从哪里算起", selection: Binding(
                get: { model.config.copyPath.relativePath.base },
                set: { model.setRelativePathBase($0) }
            )) {
                Text("Git 仓库根目录").tag(RelativePathBase.gitRoot)
                Text(folderLabel)
                    .fixedSize(horizontal: false, vertical: true)
                    .tag(RelativePathBase.folder)
            }
            .labelsHidden()
            .pickerStyle(.radioGroup)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("选择…", action: chooseFolder)
                .fixedSize()
        }
    }

    private var shortcutRow: some View {
        CopySettingRow(localized("快捷键")) {
            HotKeyRecorder(
                hotKey: shortcut?.hotKey, action: format.action, config: model.config,
                onChange: { model.setFormatShortcut($0, for: format.action) },
                onHint: { shortcutHint = $0 }
            )
            .fixedSize()
            if shortcut != nil {
                Button("清除") { model.setFormatShortcut(nil, for: format.action) }
                    .buttonStyle(.borderless)
            }
            Spacer(minLength: 0)
            if shortcut?.enabled == false {
                Text("已停用")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .help("在「快捷键」中启用。")
            }
        }
        .help("在访达中按下快捷键，直接复制这个格式。")
    }

    @ViewBuilder private var defaultControl: some View {
        if model.config.copyPath.defaultFormat == format {
            Label("默认格式", systemImage: "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(.quinary, in: Capsule())
                .fixedSize()
        } else {
            Button("设为默认") { model.setDefaultCopyPathFormat(format) }
                .controlSize(.small)
                .fixedSize()
                .help("用于一级菜单中的「复制路径」。")
        }
    }

    private var folderLabel: String {
        guard let folder = model.config.copyPath.relativePath.folder, !folder.isEmpty else { return localized("指定文件夹") }
        let home = RealUser.homeDirectory
        let path = PathFormatter.path(of: URL(filePath: folder, directoryHint: .isDirectory))
        let abbreviated = path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
        return localized("指定文件夹 \(abbreviated)")
    }

    private func chooseFolder() {
        model.setRelativePathBase(.folder)
        let panel = NSOpenPanel()
        panel.title = localized("选择相对路径从哪个文件夹算起")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if let folder = model.config.copyPath.relativePath.folder, !folder.isEmpty {
            panel.directoryURL = URL(filePath: folder, directoryHint: .isDirectory)
        }
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            model.setRelativePathFolder(PathFormatter.path(of: url))
        }
    }

    private func rememberEndOfTemplate() {
        let selection = TextSelection(insertionPoint: templateText.endIndex)
        templateSelection = selection
        lastTemplateSelection = selection
    }

    private func insert(_ token: String, for id: String) {
        let selection = templateSelection ?? lastTemplateSelection
        let ranges: [Range<String.Index>]
        switch selection?.indices {
        case .selection(let range): ranges = [range]
        case .multiSelection(let selections): ranges = Array(selections.ranges)
        case nil: ranges = [templateText.endIndex..<templateText.endIndex]
        @unknown default: ranges = [templateText.endIndex..<templateText.endIndex]
        }
        var result = ""
        var sourceIndex = templateText.startIndex
        var caretOffset = 0
        for range in ranges {
            result.append(contentsOf: templateText[sourceIndex..<range.lowerBound])
            result += token
            caretOffset = result.count
            sourceIndex = range.upperBound
        }
        result.append(contentsOf: templateText[sourceIndex...])
        templateText = result
        let caret = result.index(result.startIndex, offsetBy: caretOffset)
        let inserted = TextSelection(insertionPoint: caret)
        lastTemplateSelection = inserted
        focusedField = .template
        templateSelection = inserted
        model.updateCustomCopyFormat(id, template: result)
    }

    // 标题留着键，显示时再取译文，换语言后不用重建这张表。
    private static let variables: [(title: String.LocalizationValue, token: String)] = [
        ("完整路径", "{path}"), ("~ 开头的路径", "{tilde}"), ("名称", "{name}"),
        ("不含扩展名的名称", "{stem}"), ("扩展名", "{ext}"), ("所在文件夹", "{dir}"),
        ("文件 URL", "{url}"), ("相对路径", "{rel}"),
    ]

}

private struct CopySettingRow<Content: View>: View {
    let title: String
    var alignment: VerticalAlignment = .center
    @ViewBuilder let content: Content

    init(_ title: String, alignment: VerticalAlignment = .center, @ViewBuilder content: () -> Content) {
        self.title = title
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        HStack(alignment: alignment, spacing: 12) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)
            content
        }
        .controlSize(.small)
        .padding(.vertical, 12)
        .frame(minHeight: 48)
    }
}
