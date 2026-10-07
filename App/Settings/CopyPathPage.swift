import RightHandKit
import SwiftUI

struct CopyPathPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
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

        }
        .formStyle(.grouped)
    }

    private var copyPathExample: String {
        let url = URL(filePath: RealUser.homeDirectory, directoryHint: .isDirectory)
            .appending(path: "Documents/报告.docx")
        return PathFormatter.string(for: [url], format: model.config.copyPath.defaultFormat)
    }

}
