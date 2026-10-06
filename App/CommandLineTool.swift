import FinderSync
import Foundation
import os
import ServiceManagement
import RightHandKit

/// 命令行模式，给脚本和自动化检查用：
///
///     RightHand --status            打印访达扩展和后台服务的状态
///     RightHand --selftest          打印状态，并测试与后台服务的连接
///     RightHand --unregister-agent  注销后台服务（卸载前用）
enum CommandLineTool {
    enum Command: String {
        case status = "--status"
        case selfTest = "--selftest"
        case unregisterAgent = "--unregister-agent"
    }

    /// 只认识上面几个参数。其他参数（比如 Xcode 运行时加的）一律当作普通启动。
    static func command(from arguments: [String]) -> Command? {
        arguments.dropFirst().lazy.compactMap(Command.init(rawValue:)).first
    }

    static func run(_ command: Command) -> Int32 {
        let agent = SMAppService.agent(plistName: SharedConstants.agentPlistName)
        switch command {
        case .status:
            printStatus(agent)
            return 0
        case .selfTest:
            printStatus(agent)
            return testConnection() ? 0 : 1
        case .unregisterAgent:
            do {
                try agent.unregister()
                print("后台服务已注销")
                return 0
            } catch {
                print("注销失败：\(error.localizedDescription)")
                return 1
            }
        }
    }

    private static func printStatus(_ agent: SMAppService) {
        let agentText = switch agent.status {
        case .enabled: "已启用"
        case .requiresApproval: "等待在系统设置里允许"
        case .notFound: "找不到服务配置"
        default: "未启用"
        }
        print("访达扩展：\(FIFinderSyncController.isExtensionEnabled ? "已启用" : "未启用")")
        print("后台服务：\(agentText)")
        print("Team ID：\(CodeSigning.currentTeamID ?? "无（未签名构建）")")
        print("XPC 服务：\(SharedConstants.agentMachServiceName)")
    }

    private static func testConnection() -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        let outcome = OSAllocatedUnfairLock<Result<String, any Error>?>(initialState: nil)
        AgentClient().ping { result in
            outcome.withLock { $0 = result }
            semaphore.signal()
        }

        guard semaphore.wait(timeout: .now() + 5) == .success, let result = outcome.withLock({ $0 }) else {
            print("连接后台服务：超时")
            return false
        }
        switch result {
        case .success(let version):
            print("连接后台服务：正常（版本 \(version)）")
            return true
        case .failure(let error):
            print("连接后台服务：失败（\(error.localizedDescription)）")
            return false
        }
    }
}
