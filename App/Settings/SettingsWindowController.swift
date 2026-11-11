import AppKit
import Observation
import SwiftUI

final class SettingsWindowController: NSWindowController {
    private let model: AppModel

    private static let frameName = "RightHandSettings"
    private let toolbarDelegate: SettingsToolbarDelegate
    private let restoredPosition: Bool
    private var layoutObservation: NSKeyValueObservation?

    init(model: AppModel) {
        self.model = model
        let split = SettingsSplitViewController(model: model)
        // 便利初始化会把窗口标题绑定到内容控制器，随选中的窗格标题变化。
        let window = NSWindow(contentViewController: split)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        // 侧边栏通到窗口顶部；工具栏只用来放标题，标题跟在侧边栏右边。
        let toolbarDelegate = SettingsToolbarDelegate()
        let toolbar = NSToolbar(identifier: "RightHandSettings")
        toolbar.delegate = toolbarDelegate
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.titleVisibility = .visible
        window.isReleasedWhenClosed = false
        window.setContentSize(SettingsSplitViewController.contentSize)
        // 记住上次的位置；第一次打开时居中。
        let restoredPosition = window.setFrameUsingName(Self.frameName)
        if restoredPosition {
            let topLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
            window.setContentSize(SettingsSplitViewController.contentSize)
            window.setFrameTopLeftPoint(topLeft)
        } else {
            window.center()
        }
        window.setFrameAutosaveName(Self.frameName)
        self.toolbarDelegate = toolbarDelegate
        self.restoredPosition = restoredPosition
        super.init(window: window)
        // 内容延伸到标题栏下面，窗口要加上标题栏的高度，窗格才是完整的大小。
        // 标题栏高度要等工具栏装好才知道，所以跟着 contentLayoutRect 调整。
        let keepsPosition = restoredPosition
        layoutObservation = window.observe(\.contentLayoutRect, options: [.initial]) { window, _ in
            // 通知可能在布局过程中发出，等这一轮布局结束再改窗口大小。
            Task { @MainActor in Self.fitToPane(window, keepsPosition: keepsPosition) }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(sheetDidEnd(_:)),
            name: NSWindow.didEndSheetNotification, object: window
        )
        observeErrors()
    }

    required init?(coder: NSCoder) {
        fatalError("设置窗口不使用归档初始化")
    }

    func select(_ pane: SettingsPane) {
        (window?.contentViewController as? SettingsSplitViewController)?.select(pane)
    }

    private static func fitToPane(_ window: NSWindow, keepsPosition: Bool) {
        let size = SettingsSplitViewController.contentSize
        let titlebarHeight = window.frame.height - window.contentLayoutRect.height
        let height = size.height + titlebarHeight
        guard abs(window.frame.height - height) > 0.5 else { return }
        let topLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
        // 窗口大小跟随内容控制器的 preferredContentSize，改这里两边才一致。
        window.contentViewController?.preferredContentSize = NSSize(width: size.width, height: height)
        window.setContentSize(NSSize(width: size.width, height: height))
        if window.isVisible || keepsPosition { window.setFrameTopLeftPoint(topLeft) } else { window.center() }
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
        alert.messageText = localized("无法完成操作")
        alert.informativeText = message
        alert.addButton(withTitle: localized("关闭"))
        alert.beginSheetModal(for: window) { [weak self] _ in
            self?.presentErrorIfNeeded()
        }
    }
}

private final class SettingsToolbarDelegate: NSObject, NSToolbarDelegate {
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }
}

/// 左边是窗格列表，右边是当前窗格。
private final class SettingsSplitViewController: NSSplitViewController {
    static let contentSize = NSSize(width: SettingsLayout.sidebarWidth + SettingsLayout.width,
                                    height: SettingsLayout.height)
    private let model: AppModel
    private let navigation: SettingsNavigation
    private let content: SettingsContentViewController

    init(model: AppModel) {
        self.model = model
        let pane = SettingsPane(savedPage: model.config.settingsWindow.lastPage)
        navigation = SettingsNavigation(pane: pane)
        content = SettingsContentViewController(model: model)
        super.init(nibName: nil, bundle: nil)

        let sidebar = NSHostingController(rootView: LanguageRoot {
            SettingsSidebar(navigation: navigation) { [weak self] in
                self?.select($0)
            }
        }.environment(model))
        sidebar.sizingOptions = []
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.canCollapse = false
        sidebarItem.minimumThickness = SettingsLayout.sidebarWidth
        sidebarItem.maximumThickness = SettingsLayout.sidebarWidth
        addSplitViewItem(sidebarItem)

        let contentItem = NSSplitViewItem(viewController: content)
        contentItem.minimumThickness = SettingsLayout.width
        addSplitViewItem(contentItem)

        content.showAdvanced = { [weak self] in self?.select(.advanced) }
        content.show(pane)
        title = pane.title
        preferredContentSize = Self.contentSize
        observeLanguage()
    }

    /// 窗口标题取的是当时那门语言的窗格标题；语言变了要重新取一次。
    private func observeLanguage() {
        withObservationTracking {
            _ = model.config.language
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.title = self.navigation.pane.title
                self.observeLanguage()
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("设置窗格不使用归档初始化")
    }

    func select(_ pane: SettingsPane) {
        guard pane != navigation.pane else { return }
        navigation.pane = pane
        content.show(pane)
        title = pane.title
        model.setSettingsPage(pane.rawValue)
    }
}

/// 每个窗格只建立一次宿主，切换时只换视图：窗格里的选中和展开状态都留着，保存配置也不会重建输入框。
/// 只有换语言时例外：`LanguageRoot` 会把整棵树重建一遍。
private final class SettingsContentViewController: NSViewController {
    var showAdvanced: () -> Void = {}
    private let model: AppModel
    private var hosts: [SettingsPane: NSViewController] = [:]
    private var current: NSViewController?

    init(model: AppModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("设置窗格不使用归档初始化")
    }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: SettingsLayout.width, height: SettingsLayout.height))
    }

    func show(_ pane: SettingsPane) {
        let next = host(for: pane)
        guard next !== current else { return }
        current?.view.removeFromSuperview()
        current?.removeFromParent()
        addChild(next)
        next.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(next.view)
        NSLayoutConstraint.activate([
            next.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            next.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            next.view.topAnchor.constraint(equalTo: view.topAnchor),
            next.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        current = next
    }

    private func host(for pane: SettingsPane) -> NSViewController {
        if let host = hosts[pane] { return host }
        let content = LanguageRoot {
            SettingsPaneContent(pane: pane) { [weak self] in self?.showAdvanced() }
        }
            .environment(model)
            .frame(width: SettingsLayout.width, height: SettingsLayout.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        let host = NSHostingController(rootView: content)
        host.sizingOptions = []
        hosts[pane] = host
        return host
    }
}
