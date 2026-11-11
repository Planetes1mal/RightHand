import FinderSync
import Foundation
import os
import OSLog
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
        // 命令行模式不经过 AppModel，输出的语言在这里按配置套用。
        Localization.language = ConfigStore.load().language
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
                print(localized("后台服务已注销"))
                return 0
            } catch {
                print(localized("注销失败：\(error.localizedDescription)"))
                return 1
            }
        }
    }

    private static func printStatus(_ agent: SMAppService) {
        print(localized("访达扩展：\(FIFinderSyncController.isExtensionEnabled ? localized("已启用") : localized("未启用"))"))
        print(localized("后台服务：\(AgentStatus(agent.status).text)"))
        print(localized("Team ID：\(CodeSigning.currentTeamID ?? localized("无（未签名构建）"))"))
        print(localized("XPC 服务：\(SharedConstants.agentMachServiceName)"))
    }

    private static func testConnection() -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        let outcome = OSAllocatedUnfairLock<Result<String, any Error>?>(initialState: nil)
        AgentClient().ping { result in
            outcome.withLock { $0 = result }
            semaphore.signal()
        }

        guard semaphore.wait(timeout: .now() + 5) == .success, let result = outcome.withLock({ $0 }) else {
            report(localized("连接后台服务：超时"), ok: false)
            return false
        }
        switch result {
        case .success(let version):
            report(localized("连接后台服务：正常（版本 \(version)）"), ok: true)
            return true
        case .failure(let error):
            report(localized("连接后台服务：失败（\(error.localizedDescription)）"), ok: false)
            return false
        }
    }

    /// 同时打到标准输出和系统日志：通过 `open` 启动时看不到标准输出，只能看日志。
    private static func report(_ message: String, ok: Bool) {
        print(message)
        let logger = Logger(subsystem: SharedConstants.appBundleID, category: "SelfTest")
        if ok {
            logger.notice("\(message, privacy: .public)")
        } else {
            logger.error("\(message, privacy: .public)")
        }
    }
}
