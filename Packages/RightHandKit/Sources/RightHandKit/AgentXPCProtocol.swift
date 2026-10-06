import Foundation

/// 后台服务通过 XPC 提供的接口。
///
/// 请求和回复都用 JSON 编码的 `Data` 传递。以后加字段只改 `AgentRequest` / `AgentResponse`，
/// 这个协议本身保持不变，避免扩展和后台服务版本不一致时连不上。
@objc public protocol AgentXPCProtocol {
    /// 连通性检查。回复后台服务的版本号。
    func ping(reply: @escaping @Sendable (String) -> Void)

    /// 执行一个动作。`request` 是 JSON 编码的 `AgentRequest`，回复 JSON 编码的 `AgentResponse`。
    func perform(_ request: Data, reply: @escaping @Sendable (Data) -> Void)
}
