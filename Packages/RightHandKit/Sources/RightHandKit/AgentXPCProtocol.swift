import Foundation

@objc public protocol AgentXPCProtocol {
    func ping(reply: @escaping @Sendable (String) -> Void)

    func perform(_ request: Data, reply: @escaping @Sendable (Data) -> Void)
}
