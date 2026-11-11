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
                Notifier.post(title: localized("右手：操作没有完成"), body: response.message ?? request.action)
            }
            completion(response)
        }
    }

    static func run(_ request: AgentRequest, completion: @escaping @Sendable (AgentResponse) -> Void) {
        guard let action = MenuAction(id: request.action) else {
            completion(.failure(localized("不认识的动作：\(request.action)")))
            return
        }

        switch action {
        case .transfer(let operation):
            guard (request.context == .items || request.context == .toolbar), !request.paths.isEmpty else {
                completion(.failure(operation == .move
                    ? localized("请先在访达中选择要移动的文件或文件夹") : localized("请先在访达中选择要复制的文件或文件夹")))
                return
            }
            DispatchQueue.main.async {
                TransferController.shared.start(request, operation: operation)
            }
            // 接收任务即回复；目录选择、重名处理及完成结果由归档界面负责。
            completion(.success)

        case .openInTerminal:
            guard let directory = workingDirectory(for: request) else {
                completion(.failure(localized("没有可以在终端里打开的文件夹")))
                return
            }
            open([directory], with: configCache.current().openWith.terminal, completion: completion)

        case .openInEditor:
            let urls = request.subjectPaths.map { URL(filePath: $0) }
            guard !urls.isEmpty else {
                completion(.failure(localized("没有可以打开的项目")))
                return
            }
            open(urls, with: configCache.current().openWith.editor, completion: completion)

        case .agentSelfTest:
            Notifier.post(title: localized("右手后台服务工作正常"), body: describe(request))
            completion(.success)

        case .newFolder:
            startNewItem(request, kind: .folder, completion: completion)
        case .newFile(let template):
            startNewItem(request, kind: .file(template), completion: completion)

        case .copyPath:
            copyPaths(request, format: configCache.current().copyPath.defaultFormat, completion: completion)
        case .copyPathAs(let format):
            copyPaths(request, format: .builtIn(format), completion: completion)
        case .copyCustom(let id):
            copyPaths(request, format: .custom(id), completion: completion)
        }
    }

    private static func startNewItem(
        _ request: AgentRequest,
        kind: NewItemKind,
        completion: @escaping @Sendable (AgentResponse) -> Void
    ) {
        guard let path = request.subjectPaths.first else {
            completion(.failure(localized("没有可以新建项目的目标文件夹")))
            return
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            completion(.failure(localized("目标不存在或不是文件夹：\(path)")))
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
        format: CopyFormat,
        completion: @escaping @Sendable (AgentResponse) -> Void
    ) {
        guard !request.subjectPaths.isEmpty else {
            completion(.failure(localized("没有可以复制的路径")))
            return
        }
        let settings = configCache.current().copyPath
        do {
            let result = try CopyFormatter.format(for: request.subjectPaths.map { URL(filePath: $0) },
                                                  format: format, settings: settings)
            logger.info("复制：\(request.action, privacy: .public)，\(request.subjectPaths.count) 项，使用回退 \(result.usedFallback)")
            DispatchQueue.main.async {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                guard pasteboard.setString(result.text, forType: .string) else {
                    completion(.failure(localized("没有复制：无法写入剪贴板。")))
                    return
                }
                CopyNotice.shared.show(text: result.text, count: request.subjectPaths.count, style: settings.notice)
                completion(.success)
            }
        } catch {
            completion(.failure(error.localizedDescription))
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
        with app: AppChoice,
        completion: @escaping @Sendable (AgentResponse) -> Void
    ) {
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else {
            logger.error("找不到打开方式 App：\(app.bundleID, privacy: .public)，名称 \(app.name, privacy: .public)")
            completion(.failure(localized("没有找到「\(app.displayName)」。请在右手设置的「打开方式」里重新选择。")))
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: configuration) { _, error in
            if let error {
                completion(.failure(localized("「\(app.displayName)」打开失败：\(error.localizedDescription)")))
            } else {
                completion(.success)
            }
        }
    }

    private static func describe(_ request: AgentRequest) -> String {
        let names = request.subjectPaths.map { URL(filePath: $0).lastPathComponent }
        guard !names.isEmpty else { return localized("没有收到任何文件") }
        let shown = names.prefix(3).joined(separator: localized("、"))
        return names.count > 3 ? localized("收到 \(names.count) 个项目：\(shown) 等") : localized("收到 \(names.count) 个项目：\(shown)")
    }
}
