import RightHandKit
import SwiftUI

struct OverviewPage: View {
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

            Section("权限") {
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

        }
        .formStyle(.grouped)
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
