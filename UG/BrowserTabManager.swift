//
//  BrowserTabManager.swift
//  UG
//

import Combine
import Foundation

final class BrowserTabManager: ObservableObject {
    @Published private(set) var tabs: [BrowserViewModel]
    @Published private(set) var activeTabID: UUID
    @Published private(set) var isPrivateMode = false

    var visibleTabs: [BrowserViewModel] {
        tabs.filter { $0.isPrivate == isPrivateMode }
    }

    var regularTabCount: Int {
        tabs.filter { !$0.isPrivate }.count
    }

    var activeBrowser: BrowserViewModel {
        tabs.first(where: { $0.id == activeTabID }) ?? tabs[0]
    }

    init() {
        let firstTab = BrowserViewModel()
        tabs = [firstTab]
        activeTabID = firstTab.id
        connectNewTabHandler(for: firstTab)
    }

    func select(_ tab: BrowserViewModel) {
        guard tabs.contains(where: { $0.id == tab.id }) else { return }
        tabs.filter { $0.id != tab.id }.forEach { $0.pauseMedia() }
        activeTabID = tab.id
        isPrivateMode = tab.isPrivate
    }

    func setPrivateMode(_ enabled: Bool) {
        isPrivateMode = enabled
        if let activeTab = tabs.first(where: { $0.id == activeTabID }), activeTab.isPrivate == enabled {
            return
        }
        if let tab = tabs.first(where: { $0.isPrivate == enabled }) {
            activeTabID = tab.id
        } else {
            _ = newTab(isPrivate: enabled)
        }
    }

    func setAdBlockerEnabled(_ enabled: Bool) {
        BrowserStore.shared.setAdBlockerEnabled(enabled)
        tabs.forEach { $0.setAdBlockerEnabled(enabled) }
    }

    @discardableResult
    func newTab(isPrivate: Bool? = nil, request: URLRequest? = nil) -> BrowserViewModel {
        let privateTab = isPrivate ?? isPrivateMode
        tabs.forEach { $0.pauseMedia() }
        let tab = makeTab(isPrivate: privateTab)
        tabs.append(tab)
        activeTabID = tab.id
        isPrivateMode = privateTab
        if let request {
            tab.load(request: request)
        }
        return tab
    }

    func closeTab(_ tab: BrowserViewModel) {
        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        let wasActive = activeTabID == tab.id
        tab.stop()
        tab.clearPrivateData()
        tabs.remove(at: index)

        if !tabs.contains(where: { !$0.isPrivate }) {
            let freshRegularTab = makeTab(isPrivate: false)
            tabs.append(freshRegularTab)
        }

        guard wasActive else { return }
        if let replacement = tabs.first(where: { $0.isPrivate == tab.isPrivate }) {
            activeTabID = replacement.id
            isPrivateMode = replacement.isPrivate
        } else if let regularTab = tabs.first(where: { !$0.isPrivate }) {
            activeTabID = regularTab.id
            isPrivateMode = false
        }
    }

    func closeAllTabs() {
        tabs.forEach {
            $0.stop()
            $0.clearPrivateData()
        }
        tabs.removeAll()
        isPrivateMode = false
        _ = newTab(isPrivate: false)
    }

    private func makeTab(isPrivate: Bool) -> BrowserViewModel {
        let tab = BrowserViewModel(isPrivate: isPrivate)
        connectNewTabHandler(for: tab)
        return tab
    }

    private func connectNewTabHandler(for tab: BrowserViewModel) {
        let privateMode = tab.isPrivate
        tab.onOpenNewTab = { [weak self] request in
            DispatchQueue.main.async {
                self?.newTab(isPrivate: privateMode, request: request)
            }
        }
    }
}
