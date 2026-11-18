import Foundation
import RightHandKit

struct CopyPathExample {
    let text: String
    let note: String?

    static func make(format: CopyFormat, settings: CopyPathSettings) -> Self {
        let root = URL(filePath: RealUser.homeDirectory, directoryHint: .isDirectory)
            .appending(path: "Projects/RightHand", directoryHint: .isDirectory)
        let file = root.appending(path: localized("docs/设计.md"), directoryHint: .notDirectory)
        let gitPath = root.appending(path: ".git").path(percentEncoded: false)
        let fileSystem = CopyFileSystem(
            exists: { PathFormatter.path(of: $0) == gitPath },
            isDirectory: { $0.hasDirectoryPath },
            isPackage: { _ in false }
        )
        var exampleSettings = settings
        if settings.relativePath.base == .folder, settings.relativePath.folder?.isEmpty != false {
            exampleSettings.relativePath.fallback = .skip
        }
        let fallbackNote = localized("示例文件不在所选文件夹里，按「找不到时」处理。")
        do {
            let result = try CopyFormatter.format(for: [file], format: format, settings: exampleSettings, fileSystem: fileSystem)
            return Self(text: result.text, note: result.usedFallback && settings.relativePath.base == .folder ? fallbackNote : nil)
        } catch CopyFormattingError.folderNotSelected {
            return Self(text: localized("（先选择文件夹）"), note: nil)
        } catch CopyFormattingError.notInFolder {
            return Self(text: localized("（不会复制）"), note: fallbackNote)
        } catch CopyFormattingError.emptyTemplate {
            return Self(text: "", note: nil)
        } catch {
            return Self(text: error.localizedDescription, note: nil)
        }
    }
}
