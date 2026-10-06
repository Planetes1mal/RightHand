import Combine
import RightHandKit
import SwiftUI

/// 当前设置窗口：运行状态、复制路径和快捷键菜单。完整菜单编辑器在 M2。
struct StatusView: View {
    @Environment(AppModel.self) private var model
    @State private var isTesting = false

    var body: some View {
        Form {
            Section {
                StatusRow(
                    title: "访达扩展",
                    symbol: "puzzlepiece.extension",
                    status: model.extensionEnabled ? .ok("已启用") : .attention("未启用，右键菜单不会出现")
                ) {
                    Button("打开扩展设置…") { model.openExtensionSettings() }
                }

                StatusRow(title: "后台服务", symbol: "gearshape.2", status: model.agentRowStatus) {
                    agentButton
                }
            } header: {
                Text("运行状态")
            } footer: {
                Text("两项都显示「已启用」后，在访达里右键就能看到右手的菜单。")
            }

            Section("复制路径") {
                Picker("默认格式", selection: Binding(
                    get: { model.config.copyPath.defaultFormat },
                    set: { model.setDefaultCopyPathFormat($0) }
                )) {
                    ForEach(PathFormat.allCases, id: \.self) { format in
                        Text(format.title).tag(format)
                    }
                }
                Text("示例：\(copyPathExample)")
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Section {
                Toggle(isOn: Binding(
                    get: { model.config.quickMenu.enabled },
                    set: { model.setQuickMenuEnabled($0) }
                )) {
                    Text("在访达里用快捷键呼出右手菜单")
                    Text("菜单出现在鼠标位置，作用于选中的项目；没有选中时作用于当前文件夹")
                }

                LabeledContent("快捷键") {
                    HotKeyRecorder(hotKey: model.config.quickMenu.hotKey) { model.setQuickMenuHotKey($0) }
                }
                .disabled(!model.config.quickMenu.enabled)

                StatusRow(title: "辅助功能权限", symbol: "accessibility", status: model.accessibilityRowStatus) {
                    if model.agentRuntime?.accessibilityTrusted == false {
                        Button("去授权…") { model.requestAccessibility() }
                    }
                }

                StatusRow(title: "控制访达的权限", symbol: "folder", status: model.finderAutomationRowStatus) {
                    switch model.agentRuntime?.finderAutomation {
                    case .notDetermined:
                        Button("授权…") { model.requestFinderAutomation() }
                    case .denied:
                        Button("去系统设置…") { model.requestFinderAutomation() }
                    default:
                        EmptyView()
                    }
                }
            } header: {
                Text("快捷键菜单")
            } footer: {
                Text("访达扩展的菜单项只能排在右键菜单最后，快捷键菜单是给常用操作的快速入口。它需要两个权限：辅助功能用来监听快捷键，控制访达用来读取你选中的项目。")
            }

            Section("连接测试") {
                LabeledContent {
                    Button(isTesting ? "测试中…" : "测试") {
                        Task {
                            isTesting = true
                            await model.testConnection()
                            isTesting = false
                        }
                    }
                    .disabled(isTesting)
                } label: {
                    Text("与后台服务通信")
                    if let result = model.connectionResult {
                        Text(result.text)
                    }
                }
            }

            if let error = model.lastError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            // 打开窗口时自动测一次连接，不用每次手动点
            model.refresh()
            if model.agentStatus == .enabled {
                isTesting = true
                await model.testConnection()
                isTesting = false
            }
        }
        // 从系统设置切回来时刷新状态
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
    }

    private var copyPathExample: String {
        let url = URL(filePath: RealUser.homeDirectory, directoryHint: .isDirectory)
            .appending(path: "Documents/报告.docx")
        return PathFormatter.string(for: [url], format: model.config.copyPath.defaultFormat)
    }

    @ViewBuilder private var agentButton: some View {
        switch model.agentStatus {
        case .enabled:
            Button("停用") { model.disableAgent() }
        case .requiresApproval:
            Button("去系统设置允许…") { model.openLoginItemsSettings() }
        case .notRegistered, .missingConfiguration:
            Button("启用") { model.enableAgent() }
        }
    }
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
