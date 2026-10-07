import RightHandKit
import SwiftUI

struct AdvancedPane: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingReset = false
    @State private var resetDone = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("运行状态").font(.headline)
            PaneGroup {
                stateRow("访达扩展", status: model.extensionEnabled ? .ok("已启用") : .attention("未启用，右键菜单不会出现")) {
                    Button("扩展设置…") { model.openExtensionSettings() }
                }
                Divider()
                stateRow("后台服务", status: model.agentRowStatus) { agentButton }
            }
            .padding(.bottom, 10)
            Text("权限").font(.headline)
            PaneGroup {
                stateRow("辅助功能", subtitle: "用来监听快捷键", status: model.accessibilityRowStatus) {
                    if model.agentRuntime?.accessibilityTrusted == false {
                        Button("去授权…") { model.requestAccessibility() }
                    }
                }
                Divider()
                stateRow("控制访达", subtitle: "用来读取访达里选中的项目", status: model.finderAutomationRowStatus) {
                    switch model.agentRuntime?.finderAutomation {
                    case .notDetermined: Button("授权…") { model.requestFinderAutomation() }
                    case .denied: Button("去系统设置…") { model.requestFinderAutomation() }
                    default: EmptyView()
                    }
                }
            }
            .padding(.bottom, 10)
            Text("维护").font(.headline)
            PaneGroup {
                HStack(spacing: 10) {
                    Text("和后台服务的连接")
                    Spacer(minLength: 8)
                    if model.isTestingConnection {
                        Text("正在连接…").font(.callout).foregroundStyle(.secondary)
                    } else if let result = model.connectionResult {
                        switch result {
                        case .connected: StatusValue(status: .ok("连接正常"))
                        case .failed(let reason): StatusValue(status: .attention("连接失败：\(reason)"))
                        }
                    }
                    Button(model.isTestingConnection ? "测试中…" : "测试") {
                        Task { await model.testConnection() }
                    }
                    .disabled(model.isTestingConnection)
                }.frame(minHeight: 40)
                Divider()
                HStack {
                    Text("配置文件")
                    Spacer()
                    Text("config.json").font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    Button("在访达中显示") { model.revealConfig() }
                }.frame(height: 40)
                Divider()
                HStack {
                    Text("所有设置")
                    Spacer()
                    if resetDone {
                        StatusValue(status: .ok("已恢复默认设置"))
                    }
                    Button("恢复默认设置…") { confirmingReset = true }
                        .foregroundStyle(.red)
                }.frame(height: 40)
            }
            Spacer(minLength: 0)
        }
        .controlSize(.small)
        .frame(width: 516)
        .padding(.top, 18)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onDisappear { resetDone = false }
        .alert("恢复默认设置？", isPresented: $confirmingReset) {
            Button("取消", role: .cancel) {}
            Button("恢复默认", role: .destructive) { resetDone = model.resetAllSettings() }
        } message: {
            Text("菜单、复制格式、打开方式和快捷键都会回到默认。\n自建分组和自定义格式会被删掉。")
        }
    }

    private func stateRow<Accessory: View>(_ title: String, subtitle: String? = nil,
                                          status: RowStatus, @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Text(title)
                if let subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: true, vertical: true)
            Spacer(minLength: 8)
            StatusValue(status: status)
            accessory()
        }
        .frame(minHeight: 40)
    }

    @ViewBuilder private var agentButton: some View {
        switch model.agentStatus {
        case .enabled: Button("停用") { model.disableAgent() }
        case .requiresApproval: Button("去系统设置允许…") { model.openLoginItemsSettings() }
        case .notRegistered, .missingConfiguration: Button("启用") { model.enableAgent() }
        }
    }
}
