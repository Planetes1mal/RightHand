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
                        Text(format.title).tag(CopyFormat.builtIn(format))
                    }
                    ForEach(model.config.copyPath.customFormats) { format in
                        Text(format.displayName).tag(CopyFormat.custom(format.id))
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
            .appending(path: "Projects/RightHand/docs/设计.md")
        let root = URL(filePath: RealUser.homeDirectory, directoryHint: .isDirectory)
            .appending(path: "Projects/RightHand")
        let settings = model.config.copyPath
        let fileSystem = CopyFileSystem(
            exists: { PathFormatter.path(of: $0) == PathFormatter.path(of: root.appending(path: ".git")) },
            isDirectory: { $0.hasDirectoryPath },
            isPackage: { _ in false }
        )
        do {
            return try CopyFormatter.format(for: [url], format: settings.defaultFormat, settings: settings, fileSystem: fileSystem).text
        } catch {
            return error.localizedDescription
        }
    }

}
