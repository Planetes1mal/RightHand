import Foundation
import OSLog
import RightHandKit

/// 处理设置 App 发来的控制命令（查询状态、重新读配置等）。
@MainActor
protocol AgentCommandHandling: AnyObject, Sendable {
    /// 请求权限这类命令要等用户在系统窗口里做出选择，所以是 async
    func handle(_ command: AgentCommand) async -> AgentResponse
}

/// XPC 服务端：接受设置 App 和访达扩展的连接。
/// 控制命令交给 `AgentCommandHandling`，菜单动作交给 `ActionRunner`。
///
/// XPC 在自己的队列上调用这里的方法，所以这个类不隔离到主线程。
/// 调用方的代码签名已经由 listener 校验过（见 `AgentAppDelegate`）。
nonisolated final class AgentService: NSObject, NSXPCListenerDelegate, AgentXPCProtocol, Sendable {
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "AgentService")
    private let commands: any AgentCommandHandling

    init(commands: any AgentCommandHandling) {
        self.commands = commands
        super.init()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        logger.info("接受来自 pid \(newConnection.processIdentifier) 的连接")
        newConnection.exportedInterface = NSXPCInterface(with: AgentXPCProtocol.self)
        newConnection.exportedObject = self
        newConnection.resume()
        return true
    }

    func ping(reply: @escaping @Sendable (String) -> Void) {
        reply(Bundle.main.shortVersion)
    }

    func perform(_ request: Data, reply: @escaping @Sendable (Data) -> Void) {
        let decoded: AgentRequest
        do {
            decoded = try JSONDecoder().decode(AgentRequest.self, from: request)
        } catch {
            logger.error("请求解码失败：\(error.localizedDescription, privacy: .public)")
            reply(Self.encode(.failure(localized("请求格式不对：\(error.localizedDescription)"))))
            return
        }

        if let command = AgentCommand(rawValue: decoded.action) {
            Task { @MainActor [commands] in
                reply(Self.encode(await commands.handle(command)))
            }
            return
        }

        logger.info("执行 \(decoded.action, privacy: .public)，共 \(decoded.subjectPaths.count) 个对象")
        ActionRunner.runReportingFailures(decoded) { response in
            reply(Self.encode(response))
        }
    }

    private static func encode(_ response: AgentResponse) -> Data {
        (try? JSONEncoder().encode(response)) ?? Data()
    }
}
