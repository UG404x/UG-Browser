//
//  LibraryViews.swift
//  UG
//

import QuickLook
import SwiftUI

// MARK: - Shared sheet chrome

struct SheetBackdrop: View {
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(
                colors: [Color.ugRed.opacity(0.2), Color.clear],
                center: .top,
                startRadius: 0,
                endRadius: 340
            )
        }
        .ignoresSafeArea()
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.ugRed)
                .shadow(color: Color.ugRed.opacity(0.5), radius: 16)

            Text(title)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 40)
    }
}

private struct SheetHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)

            Spacer()

            trailing()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }
}

private struct GlassCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }
}

private extension View {
    func glassCard() -> some View {
        modifier(GlassCard())
    }
}

// MARK: - History

struct HistoryView: View {
    @ObservedObject var store: BrowserStore
    var onOpen: (HistoryEntry) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            SheetBackdrop()

            VStack(spacing: 18) {
                SheetHeader(title: "History") {
                    if !store.history.isEmpty {
                        Button("Clear") {
                            withAnimation(.easeOut(duration: 0.2)) {
                                store.clearHistory()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ugRed)
                    }
                }
                .padding(.top, 22)
                .padding(.horizontal, 20)

                if store.history.isEmpty {
                    EmptyStateView(
                        icon: "clock.arrow.circlepath",
                        title: "No history yet",
                        subtitle: "Pages you visit will show up here."
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(store.history) { entry in
                                row(for: entry)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationBackground(Color.black)
    }

    private func row(for entry: HistoryEntry) -> some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
                onOpen(entry)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.ugRed)
                        .frame(width: 34, height: 34)
                        .background(Color.ugRed.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(entry.url)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)

                        Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.35))
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    store.removeHistory(entry)
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete entry")
        }
        .padding(12)
        .glassCard()
    }
}

// MARK: - Bookmarks

struct BookmarksView: View {
    @ObservedObject var store: BrowserStore
    var onOpen: (Bookmark) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            SheetBackdrop()

            VStack(spacing: 18) {
                SheetHeader(title: "Bookmarks") {
                    EmptyView()
                }
                .padding(.top, 22)
                .padding(.horizontal, 20)

                if store.bookmarks.isEmpty {
                    EmptyStateView(
                        icon: "bookmark",
                        title: "No bookmarks yet",
                        subtitle: "Tap the bookmark button in the address bar to save a page."
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(store.bookmarks) { bookmark in
                                row(for: bookmark)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationBackground(Color.black)
    }

    private func row(for bookmark: Bookmark) -> some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
                onOpen(bookmark)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "bookmark.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.ugRed)
                        .frame(width: 34, height: 34)
                        .background(Color.ugRed.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(bookmark.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(bookmark.url)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    store.removeBookmark(bookmark)
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete bookmark")
        }
        .padding(12)
        .glassCard()
    }
}

// MARK: - Downloads

struct DownloadsView: View {
    @ObservedObject var browser: BrowserViewModel
    @State private var previewURL: URL?

    var body: some View {
        ZStack {
            SheetBackdrop()

            VStack(spacing: 18) {
                SheetHeader(title: "Downloads") {
                    EmptyView()
                }
                .padding(.top, 22)
                .padding(.horizontal, 20)

                if browser.downloads.isEmpty {
                    EmptyStateView(
                        icon: "arrow.down.circle",
                        title: "No downloads",
                        subtitle: "Files you download from pages are saved here."
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(browser.downloads) { item in
                                row(for: item)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationBackground(Color.black)
        .quickLookPreview($previewURL)
    }

    private func row(for item: DownloadItem) -> some View {
        HStack(spacing: 10) {
            Button {
                if item.state == .finished, let fileURL = item.fileURL {
                    previewURL = fileURL
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: iconName(for: item))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(iconColor(for: item))
                        .frame(width: 36, height: 36)
                        .background(iconColor(for: item).opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.filename)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(subtitle(for: item))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.45))
                            .lineLimit(1)

                        if item.state == .downloading {
                            if item.totalBytes > 0 {
                                ProgressView(value: item.progress)
                                    .progressViewStyle(.linear)
                                    .tint(Color.ugRed)
                            } else {
                                ProgressView()
                                    .progressViewStyle(.linear)
                                    .tint(Color.ugRed)
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(item.state != .finished)

            controls(for: item)
        }
        .padding(12)
        .glassCard()
    }

    @ViewBuilder
    private func controls(for item: DownloadItem) -> some View {
        HStack(spacing: 6) {
            switch item.state {
            case .downloading:
                smallButton("xmark", label: "Cancel download") {
                    browser.cancelDownload(item)
                }
            case .finished:
                if let fileURL = item.fileURL {
                    ShareLink(item: fileURL) {
                        smallIcon("square.and.arrow.up")
                    }
                    .buttonStyle(.plain)
                }
            case .failed, .cancelled:
                EmptyView()
            }

            smallButton("trash", label: "Remove download") {
                withAnimation(.easeOut(duration: 0.2)) {
                    browser.removeDownload(item)
                }
            }
        }
    }

    private func smallButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            smallIcon(symbol)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func smallIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.65))
            .frame(width: 30, height: 30)
            .background(Color.white.opacity(0.06), in: Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func iconName(for item: DownloadItem) -> String {
        switch item.state {
        case .downloading: return "arrow.down.circle.fill"
        case .finished: return "doc.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .cancelled: return "xmark.circle.fill"
        }
    }

    private func iconColor(for item: DownloadItem) -> Color {
        switch item.state {
        case .downloading: return .ugRed
        case .finished: return .ugRed
        case .failed: return .ugRed
        case .cancelled: return .white.opacity(0.5)
        }
    }

    private func subtitle(for item: DownloadItem) -> String {
        switch item.state {
        case .downloading:
            if item.totalBytes > 0 {
                let received = ByteCountFormatter.string(fromByteCount: item.receivedBytes, countStyle: .file)
                let total = ByteCountFormatter.string(fromByteCount: item.totalBytes, countStyle: .file)
                return "\(Int(item.progress * 100))% • \(received) of \(total)"
            }
            return "Downloading…"
        case .finished:
            return "Saved • \(fileSize(for: item))"
        case .failed(let message):
            return message
        case .cancelled:
            return "Cancelled"
        }
    }

    private func fileSize(for item: DownloadItem) -> String {
        guard let fileURL = item.fileURL,
              let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let size = (attributes[.size] as? NSNumber)?.int64Value else {
            return "File"
        }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}
