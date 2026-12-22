//
//  ContentView.swift
//  UG
//

import SwiftUI
import WebKit

extension Color {
    static let ugRed = Color(red: 1.0, green: 0.13, blue: 0.19)
}

struct ContentView: View {
    @StateObject private var tabs = BrowserTabManager()
    @StateObject private var store = BrowserStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var addressFocused: Bool
    @State private var showBookmarks = false
    @State private var showHistory = false
    @State private var showDownloads = false
    @State private var showTabs = false

    private var browser: BrowserViewModel { tabs.activeBrowser }

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                ZStack {
                    ForEach(tabs.tabs) { tab in
                        BrowserSurface(browser: tab, tabs: tabs, store: store, addressFocused: $addressFocused)
                            .opacity(tab.id == tabs.activeTabID ? 1 : 0)
                            .allowsHitTesting(tab.id == tabs.activeTabID)
                            .accessibilityHidden(tab.id != tabs.activeTabID)
                            .zIndex(tab.id == tabs.activeTabID ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) { progressBar }

                ControlBar(
                    browser: browser,
                    tabs: tabs,
                    store: store,
                    addressFocused: $addressFocused,
                    showBookmarks: $showBookmarks,
                    showHistory: $showHistory,
                    showDownloads: $showDownloads,
                    showTabs: $showTabs
                )
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.22), value: tabs.activeTabID)
        .sheet(isPresented: $showBookmarks) {
            BookmarksView(store: store) { bookmark in
                showBookmarks = false
                browser.load(bookmark.url)
            }
        }
        .sheet(isPresented: $showHistory) {
            HistoryView(store: store) { entry in
                showHistory = false
                browser.load(entry.url)
            }
        }
        .sheet(isPresented: $showDownloads) {
            DownloadsView(browser: browser)
        }
        .sheet(isPresented: $showTabs) {
            TabSwitcherView(manager: tabs)
        }
        .onAppear(perform: importSharedItems)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                importSharedItems()
            }
        }
        .onOpenURL(perform: openExternalURL)
    }

    private func importSharedItems() {
        for item in SharedContentStore.takePendingItems() {
            guard let kind = item["kind"], let value = item["value"] else { continue }
            let tab: BrowserViewModel
            switch kind {
            case "file":
                let fileURL = URL(fileURLWithPath: value)
                guard FileManager.default.fileExists(atPath: fileURL.path) else { continue }
                tab = tabs.newTab(isPrivate: false)
                tab.load(fileURL: fileURL)
            case "url", "text":
                tab = tabs.newTab(isPrivate: false)
                tab.load(value)
            default:
                continue
            }
        }
    }

    private func openExternalURL(_ url: URL) {
        guard url.isFileURL else {
            let tab = tabs.newTab(isPrivate: false)
            tab.load(url.absoluteString)
            return
        }

        let accessGranted = url.startAccessingSecurityScopedResource()
        defer {
            if accessGranted {
                url.stopAccessingSecurityScopedResource()
            }
        }
        guard let importedURL = SharedContentStore.copyToDocuments(from: url) else { return }
        let tab = tabs.newTab(isPrivate: false)
        tab.load(fileURL: importedURL)
    }

    private var background: some View {
        ZStack {
            Color.black
            RadialGradient(
                colors: [
                    Color.ugRed.opacity(0.26),
                    Color.ugRed.opacity(0.05),
                    Color.clear
                ],
                center: .top,
                startRadius: 0,
                endRadius: 460
            )
        }
        .ignoresSafeArea()
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(Color.ugRed)
                .frame(
                    width: proxy.size.width * CGFloat(min(max(browser.progress, 0), 1)),
                    height: 2.5
                )
                .shadow(color: Color.ugRed.opacity(0.9), radius: 6)
        }
        .frame(height: 2.5)
        .opacity(browser.isLoading ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: browser.isLoading)
        .animation(.easeOut(duration: 0.25), value: browser.progress)
    }
}

// MARK: - Browser surface

private struct BrowserSurface: View {
    @ObservedObject var browser: BrowserViewModel
    @ObservedObject var tabs: BrowserTabManager
    @ObservedObject var store: BrowserStore
    var addressFocused: FocusState<Bool>.Binding

    var body: some View {
        Group {
            if browser.hasStarted {
                WebView(webView: browser.webView)
                    .transition(.opacity)
            } else {
                HomeView(browser: browser, tabs: tabs, store: store, addressFocused: addressFocused)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.22), value: browser.hasStarted)
    }
}

// MARK: - Home

private struct Shortcut: Identifiable {
    let name: String
    let symbol: String
    let url: String
    var id: String { name }
}

private struct HomeView: View {
    let browser: BrowserViewModel
    @ObservedObject var tabs: BrowserTabManager
    @ObservedObject var store: BrowserStore
    var addressFocused: FocusState<Bool>.Binding

    private let shortcuts: [Shortcut] = [
        Shortcut(name: "DuckDuckGo", symbol: "magnifyingglass", url: "https://duckduckgo.com"),
        Shortcut(name: "YouTube", symbol: "play.rectangle.fill", url: "https://www.youtube.com"),
        Shortcut(name: "GitHub", symbol: "chevron.left.forwardslash.chevron.right", url: "https://github.com"),
        Shortcut(name: "Reddit", symbol: "bubble.left.and.bubble.right.fill", url: "https://www.reddit.com"),
        Shortcut(name: "Wikipedia", symbol: "book.fill", url: "https://www.wikipedia.org"),
        Shortcut(name: "X", symbol: "at", url: "https://x.com")
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer(minLength: 28)

                    VStack(spacing: 10) {
                        Text("UG")
                            .font(.system(size: 84, weight: .black, design: .rounded))
                            .foregroundStyle(Color.ugRed)
                            .shadow(color: Color.ugRed.opacity(0.65), radius: 26)
                            .shadow(color: Color.ugRed.opacity(0.3), radius: 60)

                        Text("Browse anything.")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.white.opacity(0.5))

                        Button {
                            tabs.setPrivateMode(!browser.isPrivate)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: browser.isPrivate ? "eye.slash.fill" : "eye")
                                Text(browser.isPrivate ? "Private Browsing" : "Switch to Private")
                                Image(systemName: "arrow.left.arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(browser.isPrivate ? Color.ugRed : .white.opacity(0.78))
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(
                                Capsule().stroke(
                                    browser.isPrivate ? Color.ugRed.opacity(0.5) : Color.white.opacity(0.12),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(browser.isPrivate ? "Switch to regular browsing" : "Switch to private browsing")
                    }

                    Spacer(minLength: 30)

                    if !store.bookmarks.isEmpty {
                        bookmarksSection
                            .padding(.bottom, 20)
                    }

                    shortcutsGrid

                    Spacer(minLength: 28)
                }
                .frame(minHeight: proxy.size.height)
            }
        }
    }

    private var bookmarksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("BOOKMARKS")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white.opacity(0.4))
                .tracking(1.2)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(store.bookmarks) { bookmark in
                        Button {
                            addressFocused.wrappedValue = false
                            browser.load(bookmark.url)
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: "bookmark.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Color.ugRed)
                                    .shadow(color: Color.ugRed.opacity(0.5), radius: 8)

                                Text(bookmark.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.horizontal, 8)
                            .frame(width: 112, height: 92)
                            .background(
                                .ultraThinMaterial,
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(Color.ugRed.opacity(0.28), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                store.removeBookmark(bookmark)
                            } label: {
                                Label("Remove Bookmark", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var shortcutsGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(shortcuts) { shortcut in
                Button {
                    addressFocused.wrappedValue = false
                    browser.load(shortcut.url)
                } label: {
                    VStack(spacing: 10) {
                        Image(systemName: shortcut.symbol)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Color.ugRed)
                            .shadow(color: Color.ugRed.opacity(0.5), radius: 8)

                        Text(shortcut.name)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 92)
                    .background(
                        .ultraThinMaterial,
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.ugRed.opacity(0.18), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }
}

// MARK: - Bottom bar

private struct ControlBar: View {
    @ObservedObject var browser: BrowserViewModel
    @ObservedObject var tabs: BrowserTabManager
    @ObservedObject var store: BrowserStore
    var addressFocused: FocusState<Bool>.Binding
    @Binding var showBookmarks: Bool
    @Binding var showHistory: Bool
    @Binding var showDownloads: Bool
    @Binding var showTabs: Bool

    private var isFocused: Bool { addressFocused.wrappedValue }

    private var addressBinding: Binding<String> {
        Binding(
            get: { browser.isPrivate && !isFocused ? "" : browser.addressText },
            set: { browser.addressText = $0 }
        )
    }

    var body: some View {
        HStack(spacing: 10) {
            toolButton("chevron.left", disabled: !browser.canGoBack) {
                addressFocused.wrappedValue = false
                browser.goBack()
            }

            addressField
                .frame(maxWidth: .infinity)

            toolButton("square.on.square") {
                addressFocused.wrappedValue = false
                showTabs = true
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var addressField: some View {
        HStack(spacing: 9) {
            Image(systemName: browser.isPrivate ? "eye.slash.fill" : (browser.addressIsSecure ? "lock.fill" : "magnifyingglass"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(browser.isPrivate ? Color.ugRed : Color.white.opacity(0.82))

            TextField(browser.isPrivate ? "Private Browsing" : "Search or enter website", text: addressBinding)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
                .tint(Color.ugRed)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused(addressFocused)
                .onSubmit {
                    addressFocused.wrappedValue = false
                    browser.load(browser.addressText)
                }

            Menu {
                Button {
                    browser.toggleBookmarkForCurrentPage()
                } label: {
                    Label(
                        browser.isCurrentBookmarked ? "Remove Bookmark" : "Add Bookmark",
                        systemImage: browser.isCurrentBookmarked ? "bookmark.fill" : "bookmark"
                    )
                }
                .disabled(!browser.canBookmarkCurrent)

                Button {
                    addressFocused.wrappedValue = false
                    showBookmarks = true
                } label: {
                    Label("Bookmarks", systemImage: "bookmark")
                }

                Button {
                    addressFocused.wrappedValue = false
                    showHistory = true
                } label: {
                    Label("History", systemImage: "clock.arrow.circlepath")
                }

                Button {
                    addressFocused.wrappedValue = false
                    showDownloads = true
                } label: {
                    Label(
                        browser.activeDownloadCount > 0
                            ? "Downloads (\(browser.activeDownloadCount) active)"
                            : "Downloads",
                        systemImage: "arrow.down.circle"
                    )
                }

                Button {
                    tabs.setAdBlockerEnabled(!store.isAdBlockerEnabled)
                } label: {
                    Label(
                        "Ad Blocker: \(store.isAdBlockerEnabled ? "On" : "Off")",
                        systemImage: store.isAdBlockerEnabled ? "checkmark.shield.fill" : "shield.slash"
                    )
                }

                Divider()

                Button {
                    addressFocused.wrappedValue = false
                    browser.goForward()
                } label: {
                    Label("Go Forward", systemImage: "chevron.right")
                }
                .disabled(!browser.canGoForward)

                Button {
                    if browser.isLoading {
                        browser.stop()
                    } else {
                        browser.reload()
                    }
                } label: {
                    Label(browser.isLoading ? "Stop Loading" : "Reload Page", systemImage: browser.isLoading ? "xmark" : "arrow.clockwise")
                }

                Button {
                    addressFocused.wrappedValue = false
                    browser.goHome()
                } label: {
                    Label("Start Page", systemImage: "house")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(width: 28, height: 30)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Browser options")
        }
        .padding(.horizontal, 17)
        .frame(height: 48)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .stroke(
                    isFocused ? Color.ugRed.opacity(0.75) : Color.white.opacity(0.12),
                    lineWidth: 1
                )
        )
        .shadow(color: isFocused ? Color.ugRed.opacity(0.35) : Color.clear, radius: 12)
        .animation(.easeOut(duration: 0.2), value: isFocused)
    }

    private func toolButton(
        _ symbol: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(disabled ? Color.white.opacity(0.25) : .white)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

#Preview {
    ContentView()
}
