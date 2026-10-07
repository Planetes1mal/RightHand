import AppKit
import Observation
import SwiftUI

final class SettingsWindowController: NSWindowController {
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        let tabs = SettingsTabViewController(model: model)
        // 便利初始化会把窗口标题绑定到内容控制器，随选中的窗格标题变化。
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.titleVisibility = .visible
        window.isReleasedWhenClosed = false
        window.setContentSize(SettingsTabViewController.contentSize)
        window.center()
        super.init(window: window)
        NotificationCenter.default.addObserver(
            self, selector: #selector(sheetDidEnd(_:)),
            name: NSWindow.didEndSheetNotification, object: window
        )
        observeErrors()
    }

    required init?(coder: NSCoder) {
        fatalError("设置窗口不使用归档初始化")
    }

    private func observeErrors() {
        withObservationTracking {
            _ = model.lastError
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.presentErrorIfNeeded()
                self?.observeErrors()
            }
        }
    }

    @objc private func sheetDidEnd(_ notification: Notification) {
        // 保存失败可能发生在确认提醒框关闭前，等原来的 sheet 结束后再显示错误。
        Task { @MainActor [weak self] in
            self?.presentErrorIfNeeded()
        }
    }

    private func presentErrorIfNeeded() {
        guard let message = model.lastError, let window, window.attachedSheet == nil else { return }
        model.clearLastError()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "无法完成操作"
        alert.informativeText = message
        alert.addButton(withTitle: "关闭")
        alert.beginSheetModal(for: window) { [weak self] _ in
            self?.presentErrorIfNeeded()
        }
    }
}

private final class SettingsTabViewController: NSTabViewController {
    static let contentSize = NSSize(width: 860, height: 540)
    private let model: AppModel
    private var savesSelection = false

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        transitionOptions = []
        canPropagateSelectedChildViewControllerTitle = true
        preferredContentSize = Self.contentSize

        for pane in SettingsPane.allCases {
            let content = SettingsPaneContent(pane: pane) { [weak self] in self?.select(.advanced) }
                .environment(model)
                .frame(width: Self.contentSize.width, height: Self.contentSize.height)
            let host = NSHostingController(rootView: content)
            host.title = pane.title
            host.sizingOptions = []
            host.preferredContentSize = Self.contentSize
            host.view.setFrameSize(Self.contentSize)
            let item = NSTabViewItem(viewController: host)
            item.identifier = pane.rawValue
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
            addTabViewItem(item)
        }
        select(SettingsPane(savedPage: model.config.settingsWindow.lastPage))
        view.setFrameSize(Self.contentSize)
        savesSelection = true
    }

    required init?(coder: NSCoder) {
        fatalError("设置窗格不使用归档初始化")
    }

    func select(_ pane: SettingsPane) {
        guard let index = SettingsPane.allCases.firstIndex(of: pane) else { return }
        selectedTabViewItemIndex = index
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        view.window?.toolbar?.allowsUserCustomization = false
        view.window?.toolbar?.displayMode = .iconAndLabel
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard savesSelection, let identifier = tabViewItem?.identifier as? String,
              let pane = SettingsPane(rawValue: identifier) else { return }
        model.setSettingsPage(pane.rawValue)
    }
}
