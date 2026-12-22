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
    @StateObject private var browser = BrowserViewModel()
    @StateObject private var store = BrowserStore.shared
    @FocusState private var addressFocused: Bool
    @State private var showBookmarks = false
    @State private var showHistory = false
    @State private var showDownloads = false

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                ZStack {
                    if browser.hasStarted {
                        WebView(webView: browser.webView)
                            .transition(.opacity)
                    } else {
                        HomeView(browser: browser, store: store, addressFocused: $addressFocused)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) { progressBar }

                ControlBar(
                    browser: browser,
                    store: store,
                    addressFocused: $addressFocused,
                    showBookmarks: $showBookmarks,
                    showHistory: $showHistory,
                    showDownloads: $showDownloads
                )
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.22), value: browser.hasStarted)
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

// MARK: - Home

private struct Shortcut: Identifiable {
    let name: String
    let symbol: String
    let url: String
    var id: String { name }
}

private struct HomeView: View {
    let browser: BrowserViewModel
    @ObservedObject var store: BrowserStore
    var addressFocused: FocusState<Bool>.Binding

    private let shortcuts: [Shortcut] = [
        Shortcut(name: "Google", symbol: "magnifyingglass", url: "https://www.google.com"),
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
    @ObservedObject var store: BrowserStore
    var addressFocused: FocusState<Bool>.Binding
    @Binding var showBookmarks: Bool
    @Binding var showHistory: Bool
    @Binding var showDownloads: Bool

    private var isFocused: Bool { addressFocused.wrappedValue }

    var body: some View {
        VStack(spacing: 10) {
            addressField
                .padding(.horizontal, 14)

            HStack(spacing: 0) {
                toolButton("chevron.left", disabled: !browser.canGoBack) {
                    addressFocused.wrappedValue = false
                    browser.goBack()
                }
                Spacer(minLength: 0)

                toolButton("chevron.right", disabled: !browser.canGoForward) {
                    addressFocused.wrappedValue = false
                    browser.goForward()
                }
                Spacer(minLength: 0)

                toolButton("house.fill", accent: true) {
                    addressFocused.wrappedValue = false
                    browser.goHome()
                }
                Spacer(minLength: 0)

                toolButton("bookmark") {
                    addressFocused.wrappedValue = false
                    showBookmarks = true
                }
                Spacer(minLength: 0)

                toolButton("clock.arrow.circlepath") {
                    addressFocused.wrappedValue = false
                    showHistory = true
                }
                Spacer(minLength: 0)

                toolButton("arrow.down.circle", badge: browser.activeDownloadCount) {
                    addressFocused.wrappedValue = false
                    showDownloads = true
                }
            }
            .padding(.horizontal, 22)
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var addressField: some View {
        HStack(spacing: 8) {
            Image(systemName: browser.addressIsSecure ? "lock.fill" : "magnifyingglass")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.ugRed)

            TextField("Search or type website", text: $browser.addressText)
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

            Button {
                browser.toggleBookmarkForCurrentPage()
            } label: {
                Image(systemName: browser.isCurrentBookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(
                        browser.isCurrentBookmarked
                            ? Color.ugRed
                            : Color.white.opacity(browser.canBookmarkCurrent ? 0.85 : 0.25)
                    )
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .disabled(!browser.canBookmarkCurrent)
            .accessibilityLabel(browser.isCurrentBookmarked ? "Remove bookmark" : "Add bookmark")

            Button {
                if browser.isLoading {
                    browser.stop()
                } else {
                    browser.reload()
                }
            } label: {
                Image(systemName: browser.isLoading ? "xmark" : "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(browser.isLoading ? "Stop" : "Reload")
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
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
        accent: Bool = false,
        badge: Int = 0,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(iconColor(disabled: disabled, accent: accent))
                .frame(width: 42, height: 42)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle()
                        .stroke(
                            accent ? Color.ugRed.opacity(0.35) : Color.white.opacity(0.12),
                            lineWidth: 1
                        )
                )
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Circle()
                            .fill(Color.ugRed)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 1))
                            .offset(x: 1, y: -1)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func iconColor(disabled: Bool, accent: Bool) -> Color {
        if disabled { return Color.white.opacity(0.25) }
        return accent ? Color.ugRed : Color.white
    }
}

#Preview {
    ContentView()
}
