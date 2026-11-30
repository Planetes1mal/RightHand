import AppKit
import RightHandKit
import SwiftUI
import UniformTypeIdentifiers

struct FinderEnhancementsPane: View {
    @Environment(AppModel.self) private var model
    @State private var showsFolderSettings = false
    @State private var isRecordingWindow = false
    let showPermissions: () -> Void

    private var settings: FinderEnhancementSettings { model.config.finderEnhancements }
    private var canControlFinderWindows: Bool {
        model.agentStatus == .enabled && model.agentRuntime?.accessibilityTrusted == true
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                viewGroup
                operationsGroup
                windowGroup
                if let permissionMessage = model.finderEnhancementPermissionMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                        Text(permissionMessage)
                        Spacer(minLength: 8)
                        Button("设置权限…", action: showPermissions)
                    }
                    .font(.callout)
                    .padding(.horizontal, 4)
                }
            }
            .frame(width: SettingsLayout.formWidth)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showsFolderSettings) { FinderFolderOverridesSheet() }
    }

    private var viewGroup: some View {
        FinderSettingsGroup(title: localized("文件夹视图")) {
            FinderSettingsRow(title: localized("自动应用文件夹视图")) {
                featureToggle(localized("自动应用文件夹视图"), \.viewEnabled)
            }
            Divider()
            FinderRuleFields(view: field(\.view), sort: field(\.sort), group: field(\.group))
            Divider()
            FinderSettingsRow(title: localized("按目录单独设置")) {
                if !settings.overrides.isEmpty {
                    Text(localized("\(settings.overrides.count) 项")).foregroundStyle(.secondary)
                }
                Button("设置…") { showsFolderSettings = true }
                    .accessibilityLabel("按目录单独设置")
            }
        }
    }

    private func field<Value>(_ key: WritableKeyPath<FinderViewRule, Value>) -> Binding<Value> {
        Binding(get: { settings.defaultRule[keyPath: key] }, set: { model.setFinderViewField(key, to: $0) })
    }

    private var operationsGroup: some View {
        FinderSettingsGroup(title: localized("访达操作")) {
            FinderSettingsRow(title: localized("快速前往")) {
                Button("打开…") { Task { await model.showFinderQuickGo() } }
                    .disabled(!settings.quickGoEnabled || !canControlFinderWindows)
                    .accessibilityLabel("打开快速前往")
                featureToggle(localized("快速前往"), \.quickGoEnabled)
            }
            Divider()
            FinderSettingsRow(title: localized("重新打开最近关闭的文件夹")) {
                Button("重新打开") { Task { await model.reopenFinderFolder() } }
                    .disabled(!settings.reopenEnabled || !canControlFinderWindows)
                featureToggle(localized("重新打开最近关闭的文件夹"), \.reopenEnabled)
            }
            Divider()
            FinderSettingsRow(title: localized("剪切与粘贴")) {
                Text(verbatim: "⌘X  ⌘V")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                featureToggle(localized("剪切与粘贴"), \.cutPasteEnabled)
                    .accessibilityHint("在访达中用 ⌘X 和 ⌘V 移动文件。")
            }
        }
    }

    private var windowGroup: some View {
        FinderSettingsGroup(title: localized("访达窗口")) {
            FinderSettingsRow(title: localized("应用新窗口布局")) {
                featureToggle(localized("应用新窗口布局"), \.windowLayoutEnabled)
            }
            Divider()
            FinderSettingsRow(title: localized("窗口大小和位置")) {
                if settings.windowFrame != nil {
                    Text("已记录").foregroundStyle(.secondary)
                } else if settings.windowLayoutEnabled {
                    Text("尚未记录").foregroundStyle(.secondary)
                }
                Button("记录当前窗口") {
                    guard !isRecordingWindow else { return }
                    isRecordingWindow = true
                    Task {
                        await model.captureFinderWindowFrame()
                        isRecordingWindow = false
                    }
                }
                .disabled(isRecordingWindow || !canControlFinderWindows)
            }
        }
    }

    private func featureToggle(
        _ title: String, _ keyPath: WritableKeyPath<FinderEnhancementSettings, Bool>
    ) -> some View {
        Toggle(title, isOn: Binding(
            get: { settings[keyPath: keyPath] },
            set: { model.setFinderEnhancement(keyPath, enabled: $0) }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
}

private struct FinderRuleFields: View {
    @Binding var view: FinderViewMode
    @Binding var sort: FinderSortOrder
    @Binding var group: FinderGroupOrder

    var body: some View {
        row(localized("视图"), selection: $view, choices: FinderViewMode.allCases, title: \.title)
        Divider()
        row(localized("排序方式"), selection: $sort, choices: FinderSortOrder.allCases, title: \.title)
        Divider()
        row(localized("分组方式"), selection: $group, choices: FinderGroupOrder.allCases, title: \.title)
    }

    private func row<Choice: Hashable>(_ label: String, selection: Binding<Choice>,
                                       choices: [Choice], title: KeyPath<Choice, String>) -> some View {
        FinderSettingsRow(title: label) {
            Picker(label, selection: selection) {
                ForEach(choices, id: \.self) { choice in Text(choice[keyPath: title]).tag(choice) }
            }
            .labelsHidden()
            .buttonSizing(.flexible)
            .frame(width: 186, alignment: .trailing)
        }
    }
}

private struct FinderFolderOverridesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: FinderFolderOverride?
    @State private var choosingFolder = false

    private var settings: FinderEnhancementSettings { model.config.finderEnhancements }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let draft = Binding($draft) {
                editor(draft)
            } else {
                listing
            }
        }
        .padding(24)
        .frame(width: 582)
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                let path = url.standardizedFileURL.path(percentEncoded: false)
                draft = settings.overrides.first { $0.path == path }
                    ?? FinderFolderOverride(path: path, rule: settings.defaultRule)
            }
        }
    }

    private var listing: some View {
        Group {
            SectionTitle(localized("按目录单独设置"))
            if settings.overrides.isEmpty {
                Text("暂无指定目录")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
                    .settingsSurface()
            } else {
                ScrollView {
                    PaneGroup {
                        ForEach(settings.overrides) { override in
                            let path = (override.path as NSString).abbreviatingWithTildeInPath
                            FinderSettingsRow(
                                title: path,
                                detail: [ruleDescription(override.rule),
                                         override.includesSubfolders ? localized("含子目录") : localized("仅此目录")]
                                    .joined(separator: " · ")
                            ) {
                                Button("编辑…") { draft = override }
                                    .accessibilityLabel("编辑 \(path)")
                                Button("移除", role: .destructive) { model.removeFinderFolderOverride(override.path) }
                                    .accessibilityLabel("移除 \(path)")
                            }
                            .help(override.path)
                            if override.id != settings.overrides.last?.id { Divider() }
                        }
                    }
                }
                .frame(height: min(CGFloat(settings.overrides.count) * 56, 300))
            }
            HStack {
                Button("添加目录…", systemImage: "plus") { choosingFolder = true }
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func editor(_ override: Binding<FinderFolderOverride>) -> some View {
        Group {
            SectionTitle(localized("目录规则"))
            PaneGroup {
                FinderSettingsRow(title: (override.wrappedValue.path as NSString).abbreviatingWithTildeInPath) {
                    EmptyView()
                }
                .help(override.wrappedValue.path)
                Divider()
                FinderRuleFields(view: override.rule.view, sort: override.rule.sort, group: override.rule.group)
                Divider()
                FinderSettingsRow(title: localized("也应用到子目录")) {
                    Toggle("也应用到子目录", isOn: override.includesSubfolders)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }
            }
            HStack {
                Spacer()
                Button("取消") { draft = nil }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    if model.saveFinderFolderOverride(override.wrappedValue) { draft = nil }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}

private func ruleDescription(_ rule: FinderViewRule) -> String {
    let grouping = switch rule.group {
    case .keep, .none: rule.group.title
    default: localized("按\(rule.group.title)分组")
    }
    let sorting = rule.sort == .keep ? rule.sort.title : localized("按\(rule.sort.title)排序")
    return localized("\(rule.view.title) · \(sorting) · \(grouping)")
}

private struct FinderSettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title)
            PaneGroup { content }
        }
    }
}

private struct FinderSettingsRow<Accessory: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            accessory
                .fixedSize()
        }
        .padding(.vertical, 6)
        .frame(minHeight: detail == nil ? 38 : 48)
    }
}
