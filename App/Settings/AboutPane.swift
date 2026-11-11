import AppKit
import SwiftUI

struct AboutPane: View {
    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 128, height: 128)
                .accessibilityHidden(true)
            Text("右手")
                .font(.system(size: 28, weight: .semibold))
                .padding(.top, 12)
            HStack(spacing: 8) {
                Text("RightHand")
                    .foregroundStyle(.secondary)
                Text(version)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .frame(height: 20)
                    .background(.quinary, in: Capsule())
                    .textSelection(.enabled)
            }
            .font(.callout)
            .padding(.top, 8)
            .accessibilityElement(children: .combine)
            Text("在访达右键菜单中复制路径、新建文件、打开终端与编辑器。")
                .foregroundStyle(.secondary)
                .padding(.top, 24)
        }
        .offset(y: -12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? localized("未知")
        let build = info["CFBundleVersion"] as? String ?? localized("未知")
        return localized("\(version)（\(build)）")
    }
}
