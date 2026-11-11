import Foundation

public enum AgentClientError: LocalizedError {
    case invalidProxy

    public var errorDescription: String? {
        switch self {
        case .invalidProxy: localized("无法创建到后台服务的连接")
        }
    }
}

/// 连接后台服务的 XPC 客户端，访达扩展和设置 App 共用。
///
/// 连接按需建立，失效后下次调用时自动重建。后台服务由 launchd 托管，
/// 没在运行时，第一次连接会让 launchd 把它拉起来。
public final class AgentClient: @unchecked Sendable {
    private let serviceName: String
    private let lock = NSLock()
    // 受 lock 保护
    private var connection: NSXPCConnection?

    public init(serviceName: String = SharedConstants.agentMachServiceName) {
        self.serviceName = serviceName
    }

    deinit {
        connection?.invalidate()
    }

    // MARK: - 回调接口

    public func ping(completion: @escaping @Sendable (Result<String, any Error>) -> Void) {
        guard let proxy = proxy(onError: { completion(.failure($0)) }) else { return }
        proxy.ping { completion(.success($0)) }
    }

    public func perform(
        _ request: AgentRequest,
        completion: @escaping @Sendable (Result<AgentResponse, any Error>) -> Void
    ) {
        let data: Data
        do {
            data = try JSONEncoder().encode(request)
        } catch {
            completion(.failure(error))
            return
        }
        guard let proxy = proxy(onError: { completion(.failure($0)) }) else { return }
        proxy.perform(data) { reply in
            completion(Result { try JSONDecoder().decode(AgentResponse.self, from: reply) })
        }
    }

    // MARK: - async 接口

    public func ping() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            ping { continuation.resume(with: $0) }
        }
    }

    public func perform(_ request: AgentRequest) async throws -> AgentResponse {
        try await withCheckedThrowingContinuation { continuation in
            perform(request) { continuation.resume(with: $0) }
        }
    }

    public func send(_ command: AgentCommand) async throws -> AgentResponse {
        try await perform(AgentRequest(command: command))
    }

    // MARK: - 连接管理

    private func proxy(onError: @escaping @Sendable (any Error) -> Void) -> AgentXPCProtocol? {
        let proxy = currentConnection().remoteObjectProxyWithErrorHandler(onError)
        guard let proxy = proxy as? AgentXPCProtocol else {
            onError(AgentClientError.invalidProxy)
            return nil
        }
        return proxy
    }

    private func currentConnection() -> NSXPCConnection {
        lock.lock()
        defer { lock.unlock() }

        if let connection { return connection }

        let connection = NSXPCConnection(machServiceName: serviceName, options: [])
        connection.remoteObjectInterface = NSXPCInterface(with: AgentXPCProtocol.self)
        if let requirement = CodeSigning.peerRequirement(identifiers: [SharedConstants.agentBundleID]) {
            connection.setCodeSigningRequirement(requirement)
        }
        connection.invalidationHandler = { [weak self] in
            self?.dropConnection()
        }
        connection.resume()
        self.connection = connection
        return connection
    }

    private func dropConnection() {
        lock.lock()
        connection = nil
        lock.unlock()
    }
}
