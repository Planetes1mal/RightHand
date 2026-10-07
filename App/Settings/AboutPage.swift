import SwiftUI

struct AboutPage: View {
    var body: some View {
        Form {
            Section {
                Text("右手 · RightHand").font(.title2)
                LabeledContent("版本", value: version)
            }
        }
        .formStyle(.grouped)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "未知"
        let build = info["CFBundleVersion"] as? String ?? "未知"
        return "\(version)（\(build)）"
    }
}
