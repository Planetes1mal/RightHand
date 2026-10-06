import AppKit
import OSLog
import RightHandKit

/// 执行菜单动作，供访达扩展的 XPC 请求和快捷键菜单共用。
nonisolated enum ActionRunner {
    private static let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Agent")
    static let configCache = ConfigCache(logger: Logger(subsystem: SharedConstants.appBundleID, category: "Config"))
    /// 执行动作，失败时发通知告诉用户。访达扩展和快捷键菜单都走这里。
    static func runReportingFailures(_ request: AgentRequest, completion: @escaping @Sendable (AgentResponse) -> Void) {
        run(request) { response in
            if !response.ok {
                logger.error("执行 \(request.action, privacy: .public) 失败：\(response.message ?? "")")
                Notifier.post(title: "右手：操作没有完成", body: response.message ?? request.action)
            }
            completion(response)
        }
    }

    static func run(_ request: AgentRequest, completion: @escaping @Sendable (AgentResponse) -> Void) {
        guard let action = MenuAction(id: request.action) else {
            completion(.failure("不认识的动作：\(request.action)"))
            return
        }

        switch action {
        case .openInTerminal:
            guard let directory = workingDirectory(for: request) else {
                completion(.failure("没有可以在终端里打开的文件夹"))
                return
            }
            open([directory], with: .terminal, completion: completion)

        case .openInEditor:
            let urls = request.subjectPaths.map { URL(filePath: $0) }
            guard !urls.isEmpty else {
                completion(.failure("没有可以打开的项目"))
                return
            }
            open(urls, with: .vsCode, completion: completion)

        case .agentSelfTest:
            Notifier.post(title: "右手后台服务工作正常", body: describe(request))
            completion(.success)

        case .newFolder:
            startNewItem(request, kind: .folder, completion: completion)
        case .newFile(let template):
            startNewItem(request, kind: .file(template), completion: completion)

        case .copyPath:
            copyPaths(request, format: configCache.current().copyPath.defaultFormat, completion: completion)
        case .copyPathAs(let format):
            copyPaths(request, format: format, completion: completion)
        }
    }

    private static func startNewItem(
        _ request: AgentRequest,
        kind: NewItemKind,
        completion: @escaping @Sendable (AgentResponse) -> Void
    ) {
        guard let path = request.subjectPaths.first else {
            completion(.failure("没有可以新建项目的目标文件夹"))
            return
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            completion(.failure("目标不存在或不是文件夹：\(path)"))
            return
        }
        let directory = URL(filePath: path, directoryHint: .isDirectory)
        DispatchQueue.main.async {
            NewItemController.shared.present(in: directory, kind: kind)
        }
        // 立即回复，不等待用户完成命名或授权。
        completion(.success)
    }

    private static func copyPaths(
        _ request: AgentRequest,
        format: PathFormat,
        completion: @escaping @Sendable (AgentResponse) -> Void
    ) {
        // 右键菜单在扩展里直接复制；快捷键菜单在后台服务里复制。
        guard !request.subjectPaths.isEmpty else {
            completion(.failure("没有可以复制的路径"))
            return
        }
        let text = PathFormatter.string(for: request.subjectPaths.map { URL(filePath: $0) }, format: format)
        DispatchQueue.main.async {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            completion(.success)
        }
    }

    /// 在终端里打开的文件夹：选中的是文件夹就用它本身，是文件就用它所在的文件夹。
    private static func workingDirectory(for request: AgentRequest) -> URL? {
        guard let path = request.subjectPaths.first else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else { return nil }
        let url = URL(filePath: path, directoryHint: isDirectory.boolValue ? .isDirectory : .notDirectory)
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        let isFolder = values.map { $0.isDirectory == true && $0.isPackage != true } ?? url.hasDirectoryPath
        return isFolder ? url : url.deletingLastPathComponent()
    }

    private static func open(
        _ urls: [URL],
        with app: KnownApp,
        completion: @escaping @Sendable (AgentResponse) -> Void
    ) {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else {
            completion(.failure("没有找到「\(app.name)」，请先安装"))
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: configuration) { _, error in
            if let error {
                completion(.failure("「\(app.name)」打开失败：\(error.localizedDescription)"))
            } else {
                completion(.success)
            }
        }
    }

    private static func describe(_ request: AgentRequest) -> String {
        let names = request.subjectPaths.map { URL(filePath: $0).lastPathComponent }
        guard !names.isEmpty else { return "没有收到任何文件" }
        let shown = names.prefix(3).joined(separator: "、")
        return names.count > 3 ? "收到 \(names.count) 个项目：\(shown) 等" : "收到 \(names.count) 个项目：\(shown)"
    }
}

/// M0 先写死的几个 App。M2 起由设置里的「打开方式」决定。
nonisolated struct KnownApp: Sendable {
    let name: String
    let bundleID: String

    static let terminal = KnownApp(name: "终端", bundleID: "com.apple.Terminal")
    static let vsCode = KnownApp(name: "VS Code", bundleID: "com.microsoft.VSCode")
}
