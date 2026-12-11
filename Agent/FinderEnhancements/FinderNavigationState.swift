import ApplicationServices
import Foundation

struct FinderWindowObservation {
    let window: AXUIElement
    let title: String
    let url: URL?
    let tabs: [AXUIElement]
    let selected: AXUIElement?
    let tabTitles: [AXUIElement: String]
    var frame: CGRect? = nil
    var group: AXUIElement? = nil

    var activeID: AXUIElement { selected ?? window }
    var locations: [AXUIElement] { tabs.isEmpty ? [window] : tabs }
}

struct FinderNavigationState {
    private(set) var windows: [FinderWindowObservation] = []
    private(set) var urls: [AXUIElement: URL] = [:]
    private var applied: [AXUIElement: FinderFolderTarget] = [:]
    private var activeTabByWindow: [AXUIElement: AXUIElement] = [:]

    struct Changes {
        var opened: [AXUIElement] = []
        var closed: [URL] = []
        var focusedURL: URL?
        var entered: FinderFolderTarget?
    }

    func predecessor(of current: FinderWindowObservation, among observations: [FinderWindowObservation]) -> FinderWindowObservation? {
        if let same = windows.first(where: { $0.window == current.window }) { return same }
        if let group = windows.first(where: {
            (current.group != nil && current.group == $0.group) || !Set(current.tabs).isDisjoint(with: $0.tabs)
        }) { return group }
        if let known = activeTabByWindow[current.window],
           let owner = windows.first(where: { $0.locations.contains(known) }) { return owner }
        let candidates = windows.filter { previous in
            guard let previousFrame = previous.frame, let currentFrame = current.frame,
                  previousFrame.origin == currentFrame.origin, previousFrame.width == currentFrame.width,
                  !observations.contains(where: { $0.window == previous.window }) else { return false }
            if previous.tabs.isEmpty, let first = current.tabs.first {
                return previous.title == current.tabTitles[first]
            }
            return current.tabs.isEmpty && previous.tabTitles.values.contains(current.title)
        }
        return candidates.count == 1 ? candidates[0] : nil
    }

    mutating func update(_ observations: [FinderWindowObservation], focused: AXUIElement?) -> Changes {
        var changes = Changes()
        var oldIDs = Set(windows.flatMap(\.locations))
        let newIDs = Set(observations.flatMap(\.locations))
        for current in observations {
            let previous = predecessor(of: current, among: observations)
            if let previous {
                var replacements: [(AXUIElement, AXUIElement)] = []
                if !previous.tabs.isEmpty, !current.tabs.isEmpty {
                    var remaining = previous.tabs.enumerated().filter { !current.tabs.contains($0.element) }
                    let knownActive = activeTabByWindow[current.window]
                    if let selected = current.selected, let old = remaining.firstIndex(where: { $0.element == knownActive }),
                       !previous.tabs.contains(selected) {
                        replacements.append((remaining.remove(at: old).element, selected))
                    }
                    for (index, tab) in current.tabs.enumerated() where !previous.tabs.contains(tab) {
                        if replacements.contains(where: { $0.1 == tab }) { continue }
                        if tab == current.selected, current.tabs.count > previous.tabs.count, knownActive == nil { continue }
                        let title = current.tabTitles[tab]
                        let match = remaining.firstIndex { $0.offset == index && previous.tabTitles[$0.element] == title }
                            ?? remaining.firstIndex { previous.tabTitles[$0.element] == title }
                        if let match { replacements.append((remaining.remove(at: match).element, tab)) }
                    }
                } else if previous.tabs.isEmpty, let first = current.tabs.first {
                    replacements.append((previous.window, first))
                } else if !previous.tabs.isEmpty, current.tabs.isEmpty {
                    if let survivor = activeTabByWindow[current.window], previous.tabs.contains(survivor) {
                        replacements.append((survivor, current.window))
                    } else if let url = current.url, let survivor = previous.tabs.first(where: { urls[$0] == url }) {
                        replacements.append((survivor, current.window))
                    } else if let survivor = previous.tabs.first(where: { previous.tabTitles[$0] == current.title }) {
                        replacements.append((survivor, current.window))
                    }
                }
                for (old, new) in replacements {
                    urls[new] = urls.removeValue(forKey: old)
                    applied[new] = applied.removeValue(forKey: old)
                    for key in activeTabByWindow.keys where activeTabByWindow[key] == old { activeTabByWindow[key] = new }
                    oldIDs.remove(old)
                }
                if current.url == nil, current.activeID == previous.activeID, current.title != previous.title {
                    urls.removeValue(forKey: current.activeID)
                    applied.removeValue(forKey: current.activeID)
                }
            } else if current.tabs.count <= 1 {
                changes.opened.append(current.window)
            }
            activeTabByWindow[current.window] = current.activeID
            if let url = current.url, current.tabs.isEmpty || current.selected != nil {
                urls[current.activeID] = url
                guard current.window == focused else { continue }
                changes.focusedURL = url
                guard applied[current.activeID]?.url != url else { continue }
                let target = FinderFolderTarget(window: current.window, url: url, tab: current.selected)
                changes.entered = target
                applied[current.activeID] = target
            }
        }
        for previous in windows {
            let ids = previous.locations.filter { $0 != previous.activeID } + [previous.activeID]
            for id in ids where oldIDs.contains(id) && !newIDs.contains(id) {
                if let url = urls.removeValue(forKey: id) { changes.closed.append(url) }
                applied.removeValue(forKey: id)
                activeTabByWindow = activeTabByWindow.filter { $0.value != id }
            }
        }
        windows = observations
        return changes
    }

    mutating func forgetAppliedViews() { applied.removeAll() }

    mutating func forgetAppliedView(for target: FinderFolderTarget) {
        if let key = applied.first(where: { $0.value == target })?.key {
            applied.removeValue(forKey: key)
        }
    }
}

struct FinderNavigationHistory: Codable {
    var recent: [URL] = []
    var closed: [URL] = []

    mutating func visit(_ url: URL) {
        recent = Array(([url] + recent.filter { $0 != url }).prefix(30))
    }

    mutating func close(_ url: URL) {
        closed.insert(url, at: 0)
        closed = Array(closed.prefix(30))
    }
}
