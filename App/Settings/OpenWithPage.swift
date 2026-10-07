import SwiftUI

struct OpenWithPage: View {
    var body: some View {
        Form { Section("打开方式") { Text("App 选择将在 R6 接入。") } }
            .formStyle(.grouped)
    }
}
