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
        case .custom: customFormat?.displayName ?? "未命名格式"
        }
    }

    private var shortcut: FormatShortcut? {
        model.config.shortcuts.first { $0.action == format.action }
    }

    private var example: CopyPathExample {
        CopyPathExample.make(format: format, settings: model.config.copyPath)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(name)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
                Text(customFormat == nil ? "内置格式" : "自定义格式")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .frame(minHeight: 26)
            PaneGroup {
                formatFields
                Divider()
                resultRow
                Divider()
                shortcutRow
                Divider()
                defaultRow
            }
            if let shortcutHint {
                Text(shortcutHint)
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
            }
            if customFormat?.template.isEmpty == true {
                Text("模板是空的，这个格式不会出现在菜单里。")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(menuLocationText)
                Text("示例文件是 ~/Projects/RightHand/docs/设计.md。选中多个项目时，每个项目复制成一行。")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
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

    @ViewBuilder private var formatFields: some View {
        switch format {
        case .custom(let id):
            CopySettingRow("名称") {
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
            CopySettingRow("模板") {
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
                                Text(variable.title)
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
            CopySettingRow("说明") {
                Text(Self.description(of: builtIn))
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if builtIn == .relativePath {
                Divider()
                relativeBaseRow
                Divider()
                CopySettingRow("找不到时") {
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
                    .frame(width: 190)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var relativeBaseRow: some View {
        CopySettingRow("从哪里算起", alignment: .top) {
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

    private var resultRow: some View {
        CopySettingRow("复制出来是", alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(example.text)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let note = example.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var shortcutRow: some View {
        CopySettingRow("快捷键") {
            HotKeyRecorder(
                hotKey: shortcut?.hotKey, action: format.action, config: model.config,
                onChange: { model.setFormatShortcut($0, for: format.action) },
                onHint: { shortcutHint = $0 }
            )
            .frame(minWidth: 112)
            if shortcut != nil {
                Button("清除") { model.setFormatShortcut(nil, for: format.action) }
                    .buttonStyle(.borderless)
            }
            Text(shortcut?.enabled == false ? "已在「快捷键」窗格里停用" : "在访达里按下就复制，不弹菜单")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var defaultRow: some View {
        CopySettingRow("") {
            let isDefault = model.config.copyPath.defaultFormat == format
            Toggle(isDefault ? "一级菜单里的「复制路径」正在用这个格式" : "让一级菜单里的「复制路径」用这个格式", isOn: Binding(
                get: { isDefault },
                set: { if $0 { model.setDefaultCopyPathFormat(format) } }
            ))
            .toggleStyle(.checkbox)
            .disabled(isDefault)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var menuLocationText: String {
        let items = model.config.menu.items
        for position in MenuEditing.positions(in: items) {
            guard let item = MenuEditing.item(at: position, in: items), item.kind == .action(format.action) else { continue }
            let location = MenuEditing.locationTitle(at: position, in: items, using: model.config)
                + (item.enabled ? "" : "（已关掉）")
            return "在菜单里的位置：\(location)。位置和显示在「菜单」窗格里调整。"
        }
        return "在菜单里的位置：不在通用菜单里。位置和显示在「菜单」窗格里调整。"
    }

    private var folderLabel: String {
        guard let folder = model.config.copyPath.relativePath.folder, !folder.isEmpty else { return "指定文件夹" }
        let home = RealUser.homeDirectory
        let path = PathFormatter.path(of: URL(filePath: folder, directoryHint: .isDirectory))
        let abbreviated = path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
        return "指定文件夹 \(abbreviated)"
    }

    private func chooseFolder() {
        model.setRelativePathBase(.folder)
        let panel = NSOpenPanel()
        panel.title = "选择相对路径从哪个文件夹算起"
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

    private static let variables: [(title: String, token: String)] = [
        ("完整路径", "{path}"), ("~ 开头的路径", "{tilde}"), ("名称", "{name}"),
        ("不含扩展名的名称", "{stem}"), ("扩展名", "{ext}"), ("所在文件夹", "{dir}"),
        ("文件 URL", "{url}"), ("相对路径", "{rel}"),
    ]

    private static func description(of format: PathFormat) -> String {
        switch format {
        case .fullPath: "文件的完整路径。"
        case .tildePath: "把主目录换成 ~，更短。"
        case .name: "只要名称，带扩展名。"
        case .nameWithoutExtension: "只要名称，不带扩展名。"
        case .parentPath: "所在文件夹的完整路径。"
        case .shellEscaped: "用单引号括起来，能直接粘贴到终端里。"
        case .fileURL: "file:// 开头的地址，中文会被编码。"
        case .relativePath: "从 Git 仓库根目录或指定的文件夹算起。"
        }
    }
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
                .frame(width: 70, alignment: .leading)
            content
        }
        .controlSize(.small)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
    }
}
