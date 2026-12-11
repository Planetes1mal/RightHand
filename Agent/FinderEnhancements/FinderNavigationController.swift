import AppKit
import ApplicationServices
import OSLog
import RightHandKit
import SwiftUI

@MainActor
final class FinderNavigationController {
    private let onEnter: (FinderFolderTarget) -> Void
    private let logger = Logger(subsystem: SharedConstants.appBundleID, category: "FinderNavigation")
    private var settings = FinderEnhancementSettings()
    private var favorites: [String] = []
    private var state = FinderNavigationState()
    private var history: FinderNavigationHistory?
    private var timer: Timer?
    private var observer: AXObserver?
    private var observedPID: pid_t?
    private var hasInventory = false
    private var panel: NewItemPanel?
    private var opening: Task<Void, Never>?
    private var scheduledRefresh: Task<Void, Never>?

    private let historyFile: URL?

    init(historyFile: URL? = ConfigStore.fileURL?.deletingLastPathComponent().appending(path: "finder-navigation-history.json"),
         onEnter: @escaping (FinderFolderTarget) -> Void) {
        self.historyFile = historyFile
        self.onEnter = onEnter
    }

    isolated deinit {
        timer?.invalidate()
        stopObserving()
        opening?.cancel()
    }

    func apply(_ config: RightHandConfig) {
        let old = settings
        settings = config.finderEnhancements
        favorites = config.transfer.favorites
        if !settings.quickGoEnabled { dismissPicker() }
        if old.quickGoEnabled != settings.quickGoEnabled || old.reopenEnabled != settings.reopenEnabled {
            opening?.cancel()
        }
        if old.viewEnabled != settings.viewEnabled { state.forgetAppliedViews() }
        guard settings.needsFolderPath || settings.windowLayoutEnabled else {
            timer?.invalidate()
            timer = nil
            stopObserving()
            return
        }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { _ = self?.refresh() }
            }
        }
        refresh()
    }

    func retryViewOnReturn(to target: FinderFolderTarget) {
        state.forgetAppliedView(for: target)
    }

    func captureWindowFrame() -> FinderWindowFrame? {
        guard let finder = FinderWindow.application,
              let window = FinderWindow.element(AXUIElementCreateApplication(finder.processIdentifier), kAXMainWindowAttribute),
              FinderWindow.isBrowser(window), FinderWindow.canArrange(window),
              let frame = FinderWindow.frame(of: window) else { return nil }
        return FinderWindowFrame(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height)
    }

    private func stopObserving() {
        scheduledRefresh?.cancel()
        scheduledRefresh = nil
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
        observedPID = nil
        hasInventory = false
        state = FinderNavigationState()
    }

    private func observe(_ finder: NSRunningApplication) {
        guard observedPID != finder.processIdentifier else { return }
        stopObserving()
        observedPID = finder.processIdentifier
        var created: AXObserver?
        let result = AXObserverCreate(finder.processIdentifier, { _, _, _, context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<FinderNavigationController>.fromOpaque(context).takeUnretainedValue().scheduleRefresh()
            }
        }, &created)
        guard result == .success, let created else { return }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        for name in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXTitleChangedNotification,
                     kAXSelectedChildrenChangedNotification, kAXUIElementDestroyedNotification] {
            AXObserverAddNotification(created, app, name as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created
    }

    private func scheduleRefresh() {
        guard scheduledRefresh == nil else { return }
        scheduledRefresh = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled, let self else { return }
            self.scheduledRefresh = nil
            self.refresh()
        }
    }

    @discardableResult
    private func refresh(forPicker: Bool = false) -> Bool {
        guard timer != nil, opening == nil else { return false }
        guard let finder = FinderWindow.application else {
            if observedPID != nil { stopObserving() }
            return false
        }
        observe(finder)
        guard finder.isActive || forPicker || !hasInventory else { return false }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        guard let live = FinderWindow.value(app, kAXWindowsAttribute) as? [AXUIElement] else { return false }
        let focused = FinderWindow.focused(in: finder)
        lazy var scriptedTargets = FinderWindow.scriptedTargets()
        var windows = live.filter(FinderWindow.isBrowser).map { window in
            let tabs = FinderWindow.tabs(of: window)
            let url = settings.needsFolderPath ? FinderWindow.folder(of: window) { window, title in
                FinderWindow.scriptedFolder(of: window, title: title, in: scriptedTargets)
            } : nil
            return FinderWindowObservation(window: window, title: FinderWindow.title(window), url: url,
                                           tabs: tabs.all, selected: tabs.selected,
                                           tabTitles: Dictionary(tabs.all.map { ($0, FinderWindow.title($0)) },
                                                                 uniquingKeysWith: { first, _ in first }), frame: FinderWindow.frame(of: window), group: tabs.group)
        }
        let predecessors = Set(windows.compactMap { state.predecessor(of: $0, among: windows)?.window })
        for previous in state.windows where !predecessors.contains(previous.window) {
            var role: CFTypeRef?
            if AXUIElementCopyAttributeValue(previous.window, kAXRoleAttribute as CFString, &role) != .invalidUIElement {
                windows.append(previous)
            }
        }
        let changes = state.update(windows, focused: finder.isActive ? focused : nil)
        if hasInventory, settings.windowLayoutEnabled, let frame = settings.windowFrame {
            for window in changes.opened { FinderWindow.arrange(window, using: frame) }
        }
        hasInventory = true
        if settings.reopenEnabled, !changes.closed.isEmpty {
            updateHistory { history in for url in changes.closed { history.close(url) } }
        }
        if settings.quickGoEnabled, let url = changes.focusedURL, navigationHistory().recent.first != url {
            updateHistory { $0.visit(url) }
        }
        if settings.viewEnabled, let target = changes.entered { onEnter(target) }
        return true
    }

    private func navigationHistory() -> FinderNavigationHistory {
        if let history { return history }
        let result = historyFile.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(FinderNavigationHistory.self, from: $0) } ?? FinderNavigationHistory()
        history = result
        return result
    }

    private func updateHistory(_ edit: (inout FinderNavigationHistory) -> Void) {
        var updated = navigationHistory()
        edit(&updated)
        history = updated
        guard let historyFile else { return }
        do {
            try FileManager.default.createDirectory(at: historyFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(updated).write(to: historyFile, options: .atomic)
        } catch { logger.error("访达导航历史保存失败：\(error.localizedDescription)") }
    }

    private var openPlaces: [FinderNavigationPlace] {
        state.windows.flatMap { window in
            window.locations.compactMap { id -> FinderNavigationPlace? in
                let url = id == window.activeID ? window.url : state.urls[id]
                let name = window.tabTitles[id] ?? window.title
                guard url != nil || (window.activeID != id && !name.isEmpty) else { return nil }
                return FinderNavigationPlace(section: .opened, name: name, url: url, window: window.window,
                                             tab: window.tabs.contains(id) ? id : nil)
            }
        }
    }

    private func existingPlace(for place: FinderNavigationPlace) -> FinderNavigationPlace? {
        guard let url = place.url else { return place }
        guard refresh(forPicker: true) else { return nil }
        let matches = openPlaces.filter { $0.url == url }
        return matches.first { $0.window == place.window && $0.tab == place.tab } ?? matches.first
    }

    func showQuickGo() {
        guard settings.quickGoEnabled else { return }
        if let panel, panel.isVisible { panel.makeKeyAndOrderFront(nil); return }
        guard FinderWindow.application != nil else { report(localized("请在系统设置中允许右手使用辅助功能。")); return }
        let open = refresh(forPicker: true) ? openPlaces : []
        let places = favorites.map { FinderNavigationPlace(section: .favorites, url: URL(filePath: $0, directoryHint: .isDirectory)) }
            + open + navigationHistory().recent.map { FinderNavigationPlace(section: .recent, url: $0) }
        let picker = NewItemPanel(contentRect: NSRect(x: 0, y: 0, width: 510, height: 380),
                                  styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
        picker.title = localized("快速前往")
        picker.level = .floating
        picker.hidesOnDeactivate = false
        picker.isReleasedWhenClosed = false
        picker.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        picker.onCancel = { [weak self] in self?.dismissPicker() }
        picker.contentView = NSHostingView(rootView: FinderNavigationPicker(places: places) { [weak self] place, newTab in
            guard let self, self.settings.quickGoEnabled else { return }
            self.dismissPicker()
            let existing = newTab ? nil : self.existingPlace(for: place)
            self.navigate(url: place.url, existing: existing, reopening: false)
        }.pinnedLanguage())
        picker.center()
        panel = picker
        picker.makeKeyAndOrderFront(nil)
    }

    func reopenLastClosed() {
        guard settings.reopenEnabled else { return }
        refresh(forPicker: true)
        guard let url = navigationHistory().closed.first(where: FinderNavigationOpen.isDirectory) else {
            report(localized("没有可重新打开的文件夹。"))
            return
        }
        navigate(url: url, existing: nil, reopening: true)
    }

    private func navigate(url: URL?, existing: FinderNavigationPlace?, reopening: Bool) {
        guard opening == nil else { return }
        let source = NSWorkspace.shared.frontmostApplication
        opening = Task { [weak self] in
            guard let self else { return }
            do {
                if let existing, let window = existing.window {
                    try await FinderNavigationOpen.focus(window, tab: existing.tab)
                } else if let url {
                    try await FinderNavigationOpen.newTab(at: url)
                    if reopening {
                        self.updateHistory { history in
                            if let index = history.closed.firstIndex(of: url) { history.closed.remove(at: index) }
                        }
                    }
                }
            } catch where !Task.isCancelled {
                if source?.isActive == true || FinderWindow.application?.isActive != false {
                    self.report(error.localizedDescription)
                }
            }
            catch {}
            self.opening = nil
            self.refresh()
        }
    }

    private func dismissPicker() {
        panel?.close()
        panel = nil
    }

    private func report(_ message: String) {
        let alert = NSAlert()
        alert.messageText = localized("访达导航")
        alert.informativeText = message
        alert.addButton(withTitle: localized("好"))
        alert.window.level = .floating
        alert.runModal()
    }
}
