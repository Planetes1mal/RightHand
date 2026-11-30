import AppKit
import FinderSync
import Observation
import OSLog
import ServiceManagement
import RightHandKit

@Observable
final class AppModel {
    enum ConnectionResult {
        case connected(version: String)
        case failed(String)

        var text: String {
            switch self {
            case .connected(let version): localized("连接正常（后台服务 \(version)）")
            case .failed(let reason): localized("连接失败：\(reason)")
            }
        }
    }

    private(set) var extensionEnabled = false
    private(set) var agentStatus: AgentStatus = .notRegistered
    private(set) var isTestingConnection = false
    private(set) var connectionResult: ConnectionResult?
    private(set) var lastError: String?
    private(set) var config = ConfigStore.load() {
        didSet { Localization.language = config.language }
    }
    private(set) var transferHistory = TransferHistoryStore.load()
    private(set) var agentRuntime: AgentRuntimeStatus?

    @ObservationIgnored private let agentService = SMAppService.agent(plistName: SharedConstants.agentPlistName)
    @ObservationIgnored private let client = AgentClient()
    @ObservationIgnored private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "Settings")

    init() {
        Localization.language = config.language
    }

    var agentRowStatus: RowStatus {
        agentStatus == .enabled ? .ok(agentStatus.text) : .attention(agentStatus.text)
    }

    var accessibilityRowStatus: RowStatus {
        guard let agentRuntime else { return .attention(localized("后台服务没有运行，无法检查")) }
        return agentRuntime.accessibilityTrusted ? .ok(localized("已授权")) : .attention(localized("未授权，快捷键菜单还不能用"))
    }

    var finderAutomationRowStatus: RowStatus {
        guard let agentRuntime else { return .attention(localized("后台服务没有运行，无法检查")) }
        return switch agentRuntime.finderAutomation {
        case .granted: .ok(localized("已授权"))
        case .denied: .attention(localized("已拒绝，需要到系统设置里打开"))
        case .notDetermined: .attention(localized("还没授权，第一次用快捷键菜单时也会询问"))
        case .unknown: .attention(localized("暂时查不到"))
        }
    }

    var finderEnhancementPermissionMessage: String? {
        let settings = config.finderEnhancements
        let usesFinderFolders = settings.viewEnabled || settings.quickGoEnabled || settings.reopenEnabled || settings.windowLayoutEnabled
        guard usesFinderFolders || settings.cutPasteEnabled else { return nil }
        guard agentStatus == .enabled, let runtime = agentRuntime else {
            return localized("请检查后台服务状态。")
        }
        if settings.cutPasteEnabled, runtime.finderAutomation != .granted {
            return runtime.accessibilityTrusted
                ? localized("请检查控制访达权限。")
                : localized("请检查辅助功能与控制访达权限。")
        }
        if !runtime.accessibilityTrusted { return localized("请检查辅助功能权限。") }
        if usesFinderFolders, runtime.finderAutomation != .granted {
            return localized("如果访达隐藏了路径栏，或右手无法读取当前目录，请授权控制访达。")
        }
        return nil
    }

    func refresh() {
        config = ConfigStore.load()
        extensionEnabled = FIFinderSyncController.isExtensionEnabled
        agentStatus = AgentStatus(agentService.status)
        Task { await refreshAgentRuntime() }
    }

    func refreshAgentRuntime() async {
        guard agentStatus == .enabled else {
            agentRuntime = nil
            return
        }
        agentRuntime = try? await client.send(.status).status
    }


    func setDefaultCopyPathFormat(_ format: CopyFormat) {
        config = ConfigStore.load()
        config.copyPath.defaultFormat = format
        saveConfig()
    }

    func setCopyNotice(_ notice: CopyNoticeStyle) {
        config = ConfigStore.load()
        config.copyPath.notice = notice
        saveConfig()
    }

    func setRelativePathBase(_ base: RelativePathBase) {
        config = ConfigStore.load()
        config.copyPath.relativePath.base = base
        saveConfig()
    }

    func setRelativePathFolder(_ path: String) {
        config = ConfigStore.load()
        config.copyPath.relativePath.base = .folder
        config.copyPath.relativePath.folder = path
        saveConfig()
    }

    func setRelativePathFallback(_ fallback: RelativePathFallback) {
        config = ConfigStore.load()
        config.copyPath.relativePath.fallback = fallback
        saveConfig()
    }

    func addCustomCopyFormat() -> String? {
        let id = UUID().uuidString
        config = ConfigEditing.addingCustomFormat(to: ConfigStore.load(), id: id)
        guard saveConfig() else { return nil }
        logger.notice("新建自定义格式：\(id, privacy: .public)")
        return id
    }

    func updateCustomCopyFormat(_ id: String, name: String? = nil, template: String? = nil) {
        config = ConfigStore.load()
        guard let index = config.copyPath.customFormats.firstIndex(where: { $0.id == id }) else { return }
        if let name { config.copyPath.customFormats[index].name = name }
        if let template { config.copyPath.customFormats[index].template = template }
        saveConfig()
    }

    @discardableResult func deleteCustomCopyFormat(_ id: String) -> Bool {
        config = ConfigEditing.deletingCustomFormat(id, from: ConfigStore.load())
        guard saveConfig() else { return false }
        logger.notice("删除自定义格式：\(id, privacy: .public)")
        return true
    }

    func setFormatShortcut(_ hotKey: HotKey?, for action: MenuAction) {
        config = ConfigStore.load()
        guard action.copyFormat != nil else { return }
        if let hotKey {
            if let message = ShortcutValidation.message(for: hotKey, recording: action, config: config) {
                lastError = message
                return
            }
            if let index = config.shortcuts.firstIndex(where: { $0.action == action }) {
                config.shortcuts[index].hotKey = hotKey
            } else {
                config.shortcuts.append(FormatShortcut(action: action, hotKey: hotKey))
            }
        } else {
            config.shortcuts.removeAll { $0.action == action }
        }
        if saveConfig() {
            logger.notice("格式快捷键：\(action.id, privacy: .public)，\(hotKey?.displayString ?? "清除", privacy: .public)")
        }
    }

    func setFormatShortcutEnabled(_ enabled: Bool, for action: MenuAction) {
        config = ConfigStore.load()
        guard let index = config.shortcuts.firstIndex(where: { $0.action == action }) else { return }
        config.shortcuts[index].enabled = enabled
        let combination = config.shortcuts[index].hotKey.displayString
        if saveConfig() {
            logger.notice("格式快捷键：\(action.id, privacy: .public)，\(combination, privacy: .public)，\(enabled ? "启用" : "停用", privacy: .public)")
        }
    }

    func setQuickMenuEnabled(_ enabled: Bool) {
        config = ConfigStore.load()
        config.quickMenu.enabled = enabled
        saveConfig()
    }

    func setQuickMenuHotKey(_ hotKey: HotKey) {
        config = ConfigStore.load()
        if let message = ShortcutValidation.message(for: hotKey, recording: nil, config: config) {
            lastError = message
            return
        }
        config.quickMenu.hotKey = hotKey
        saveConfig()
    }

    func setMenuItems(_ items: [MenuItemConfig], scene: MenuScene? = nil) {
        config = ConfigStore.load()
        if let scene { config.menu.scenes[scene] = items }
        else { config.menu.items = items }
        if saveConfig() {
            logger.notice("已保存菜单：\(scene?.title ?? "通用", privacy: .public)，一级 \(MenuEditing.topLevelCount(in: items)) 项")
        }
    }

    func setMenuSceneEnabled(_ enabled: Bool, scene: MenuScene) {
        config = ConfigEditing.settingSeparateMenu(enabled, for: scene, in: ConfigStore.load())
        if saveConfig() {
            logger.notice("场景单独设置：\(scene.title, privacy: .public)，\(enabled ? "打开" : "关闭", privacy: .public)")
        }
    }

    func resetMenu(scene: MenuScene? = nil) {
        config = ConfigEditing.resettingMenu(for: scene, in: ConfigStore.load())
        if saveConfig() { logger.notice("已恢复默认菜单：\(scene?.title ?? "通用", privacy: .public)") }
    }

    func setTerminal(_ choice: AppChoice) {
        config = ConfigStore.load()
        config.openWith.terminal = choice
        if saveConfig() { logger.notice("已选择终端：\(choice.bundleID, privacy: .public)，\(choice.name, privacy: .public)") }
    }

    func setEditor(_ choice: AppChoice) {
        config = ConfigStore.load()
        config.openWith.editor = choice
        if saveConfig() { logger.notice("已选择编辑器：\(choice.bundleID, privacy: .public)，\(choice.name, privacy: .public)") }
    }

    func refreshTransferSettings() {
        config = ConfigStore.load()
        transferHistory = TransferHistoryStore.load()
    }

    func addTransferFavorites(_ paths: [String]) {
        config = ConfigStore.load()
        config.transfer = TransferSettings(favorites: config.transfer.favorites + paths)
        saveConfig()
    }

    func insertTransferFavorites(_ paths: [String], at index: Int) {
        config = ConfigStore.load()
        var favorites = config.transfer.favorites
        favorites.insert(contentsOf: paths.filter { !favorites.contains($0) }, at: min(max(index, 0), favorites.count))
        config.transfer = TransferSettings(favorites: favorites)
        saveConfig()
    }

    func clearTransferHistory() {
        do {
            try TransferHistoryStore.clear()
            logger.notice("已清除最近目录")
        } catch {
            lastError = localized("清除最近目录失败：\(error.localizedDescription)")
        }
        transferHistory = TransferHistoryStore.load()
    }

    func moveTransferFavorite(_ path: String, to index: Int) {
        config = ConfigStore.load()
        config.transfer.moveFavorite(path, to: index)
        saveConfig()
    }

    func removeTransferFavorite(_ path: String) {
        config = ConfigStore.load()
        config.transfer.favorites.removeAll { $0 == path }
        saveConfig()
    }

    func setFinderEnhancement(_ keyPath: WritableKeyPath<FinderEnhancementSettings, Bool>, enabled: Bool) {
        updateFinderEnhancements { $0[keyPath: keyPath] = enabled }
    }

    func setFinderViewField<Value>(_ key: WritableKeyPath<FinderViewRule, Value>, to value: Value) {
        updateFinderEnhancements { $0.defaultRule[keyPath: key] = value }
    }

    func saveFinderFolderOverride(_ entry: FinderFolderOverride) -> Bool {
        updateFinderEnhancements { settings in
            if let index = settings.overrides.firstIndex(where: { $0.path == entry.path }) {
                settings.overrides[index] = entry
            } else {
                settings.overrides.append(entry)
            }
        }
    }

    func removeFinderFolderOverride(_ path: String) {
        updateFinderEnhancements { $0.overrides.removeAll { $0.path == path } }
    }

    func showFinderQuickGo() async {
        _ = await sendFinderCommand(.showFinderQuickGo)
    }

    func reopenFinderFolder() async {
        _ = await sendFinderCommand(.reopenFinderFolder)
    }

    func captureFinderWindowFrame() async {
        guard let response = await sendFinderCommand(.captureFinderWindowFrame) else { return }
        guard let frame = response.windowFrame else {
            lastError = localized("没有可记录的访达窗口。")
            return
        }
        updateFinderEnhancements { $0.windowFrame = frame }
    }

    @discardableResult private func updateFinderEnhancements(
        _ update: (inout FinderEnhancementSettings) -> Void
    ) -> Bool {
        let latest = ConfigStore.load()
        config = latest
        update(&config.finderEnhancements)
        if saveConfig() { return true }
        config = latest
        return false
    }

    private func sendFinderCommand(_ command: AgentCommand) async -> AgentResponse? {
        do {
            let response = try await client.send(command)
            if response.ok { return response }
            lastError = response.message ?? localized("无法完成访达操作。")
        } catch {
            lastError = error.localizedDescription
        }
        return nil
    }

    func setShowsMenuBarIcon(_ shows: Bool) {
        config = ConfigStore.load()
        config.showsMenuBarIcon = shows
        if saveConfig() { logger.notice("菜单栏图标：\(shows ? "显示" : "隐藏", privacy: .public)") }
    }

    func setLanguage(_ language: AppLanguage) {
        config = ConfigStore.load()
        config.language = language
        if saveConfig() { logger.notice("界面语言：\(language.rawValue, privacy: .public)") }
    }

    func clearLastError() { lastError = nil }

    func revealConfig() {
        guard let url = ConfigStore.fileURL else {
            lastError = ConfigStoreError.noContainer.localizedDescription
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @discardableResult func resetAllSettings() -> Bool {
        config = ConfigEditing.resettingSettings(in: ConfigStore.load())
        return saveConfig()
    }

    func reportUnusableApp() {
        lastError = localized("这个 App 无法使用")
    }

    func setSettingsPage(_ page: String) {
        config = ConfigStore.load()
        config.settingsWindow.lastPage = page
        saveConfig()
    }

    func requestAccessibility() {
        Task {
            _ = try? await client.send(.requestAccessibility)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
            await refreshAgentRuntime()
        }
    }

    func requestFinderAutomation() {
        Task {
            if agentRuntime?.finderAutomation == .denied {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                    NSWorkspace.shared.open(url)
                }
                return
            }
            if let status = try? await client.send(.requestFinderAutomation).status {
                agentRuntime = status
            }
        }
    }

    @discardableResult private func saveConfig() -> Bool {
        do {
            try ConfigStore.save(config)
            lastError = nil
        } catch {
            lastError = localized("保存设置失败：\(error.localizedDescription)")
            return false
        }
        Task {
            if let status = try? await client.send(.reloadConfig).status {
                agentRuntime = status
            }
        }
        return true
    }

    func enableAgent() {
        do {
            try agentService.register()
            lastError = nil
        } catch {
            lastError = localized("启用后台服务失败：\(error.localizedDescription)")
        }
        refresh()
        if agentStatus == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    func disableAgent() {
        agentService.unregister { [weak self] error in
            Task { @MainActor in
                if let error {
                    self?.lastError = localized("停用后台服务失败：\(error.localizedDescription)")
                }
                self?.refresh()
            }
        }
    }

    func openExtensionSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func testConnection() async {
        guard !isTestingConnection else { return }
        isTestingConnection = true
        defer { isTestingConnection = false }
        do {
            let version = try await client.ping()
            connectionResult = .connected(version: version)
            logger.notice("连接后台服务：正常（版本 \(version, privacy: .public)）")
        } catch {
            connectionResult = .failed(error.localizedDescription)
            logger.error("连接后台服务：失败（\(error.localizedDescription, privacy: .public)）")
        }
    }
}
