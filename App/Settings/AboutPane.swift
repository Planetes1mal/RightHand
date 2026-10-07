import SwiftUI

struct AboutPane: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "hand.point.up.left")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.white)
                .frame(width: 88, height: 88)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 20))
                .padding(.bottom, 4)
            Text("右手 · RightHand").font(.system(size: 17, weight: .bold))
            Text("版本 \(version)").foregroundStyle(.secondary)
            VStack(spacing: 5) {
                Text("给访达右键加上复制路径、新建文件、在终端和编辑器里打开这些常用操作。")
                Text("为 macOS 27 写的原生 App。")
            }
            .foregroundStyle(.secondary)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "未知"
        let build = info["CFBundleVersion"] as? String ?? "未知"
        return "\(version)（\(build)）"
    }
}
