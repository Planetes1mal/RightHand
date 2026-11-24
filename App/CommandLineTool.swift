import FinderSync
import Foundation
import os
import OSLog
import ServiceManagement
import RightHandKit

enum CommandLineTool {
    enum Command: String {
        case status = "--status"
        case selfTest = "--selftest"
        case unregisterAgent = "--unregister-agent"
    }

    static func command(from arguments: [String]) -> Command? {
        arguments.dropFirst().lazy.compactMap(Command.init(rawValue:)).first
    }

    static func run(_ command: Command) -> Int32 {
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
        let client = AgentClient()
        client.ping { result in
            outcome.withLock { $0 = result }
            semaphore.signal()
        }

        let finished = withExtendedLifetime(client) { semaphore.wait(timeout: .now() + 5) }
        guard finished == .success, let result = outcome.withLock({ $0 }) else {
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
