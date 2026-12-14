// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// The game page offers the same match action with or without a Steam account.
struct LocalGameMatchLabel: View {
    let game: LocalGame

    var body: some View {
        if game.artwork == nil {
            Label("Find Title & Cover", systemImage: "magnifyingglass")
        } else {
            Label("Change Title & Cover", systemImage: "pencil")
        }
    }
}

/// Opening the sheet, including for an import named after its ZIP, is entirely
/// local. Only submitting the editable query starts a lookup.
struct LocalArtworkPicker: View {
    let game: LocalGame
    private let afterImport: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    @State private var matches: [VNDBArtwork.Match] = []
    @State private var request: Search?
    @State private var lastPage = 0
    @State private var hasMore = false
    @State private var message: String?
    @FocusState private var editing: Bool

    private struct Search: Equatable {
        let text: String
        let page: Int
    }

    init(game: LocalGame, afterImport: Bool = false) {
        self.game = game
        self.afterImport = afterImport
        _query = State(initialValue: game.name)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("Title or VNDB ID", text: $query)
                            .focused($editing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .onSubmit { search() }
                        if !query.isEmpty {
                            Button("Clear", systemImage: "xmark.circle.fill") { query = ""; editing = true }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Search VNDB", systemImage: "magnifyingglass") { search() }
                        .disabled(request != nil || trimmed.isEmpty)
                } header: {
                    if afterImport {
                        VStack(alignment: .leading, spacing: 6) {
                            Label {
                                Text("Game Imported").font(.headline).foregroundStyle(.primary)
                            } icon: {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                            Text("“\(game.importName)” is in your library. Find its title and cover now or skip this step and match it later.")
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .textCase(nil)
                        .padding(.bottom, 6)
                    } else {
                        Text("Find your game")
                    }
                } footer: {
                    Text("Enter a title, VNDB ID or link. Searching sends your query to VNDB. Your game files stay on this device.")
                }

                if let message {
                    Text(message).foregroundStyle(.secondary)
                }
                if !matches.isEmpty {
                    Section("VNDB results") {
                        ForEach(matches) { match in
                            NavigationLink(value: match) {
                                HStack(spacing: 14) {
                                    CoverThumbnail(url: match.thumbnail)
                                    MatchLabel(match: match)
                                }
                            }
                            .accessibilityLabel("\(match.title), \(match.id)")
                        }
                    }
                } else if lastPage > 0, request == nil {
                    ContentUnavailableView("No Covers Found", systemImage: "photo",
                        description: Text("Try a different title or ID. Unrated covers and those flagged for sexual content or violence are hidden."))
                }
                if request != nil {
                    ProgressView("Searching VNDB…").frame(maxWidth: .infinity)
                } else if hasMore {
                    Button("Show More Results") { search(page: lastPage + 1) }
                }
                if let current = game.artwork, lastPage == 0, request == nil {
                    Section {
                        HStack(spacing: 14) {
                            LocalGameCover(game: game).frame(width: 56).clipShape(.rect(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(game.name).font(.headline)
                                Text("VNDB · \(current.vndbID)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Button("Reset Title & Cover", systemImage: "arrow.uturn.backward") {
                            do {
                                try LocalGameLibrary.shared.removeCover(for: game.id)
                                dismiss()
                            } catch { message = error.localizedDescription }
                        }
                    } header: {
                        Text("Current match")
                    } footer: {
                        Text("Resetting restores “\(game.importName)” and the generated cover.")
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Title & Cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(afterImport ? "Skip" : "Cancel") { dismiss() }
                }
            }
            .navigationDestination(for: VNDBArtwork.Match.self) { match in
                CoverPreview(gameID: game.id, match: match) { dismiss() }
            }
            .onChange(of: query) { reset() }
            .task(id: request) {
                guard let request else { return }
                await load(request)
            }
        }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func reset() {
        request = nil
        matches = []
        lastPage = 0
        hasMore = false
        message = nil
    }

    private func search(page: Int = 1) {
        guard request == nil, !trimmed.isEmpty else { return }
        editing = false
        if page == 1 { reset() }
        message = nil
        request = Search(text: trimmed, page: page)
    }

    private func load(_ search: Search) async {
        do {
            let page = try await VNDBArtwork.search(search.text, page: search.page)
            guard !Task.isCancelled, request == search else { return }
            var ids = Set(matches.map(\.id))
            matches += page.matches.filter { ids.insert($0.id).inserted }
            hasMore = page.more
            lastPage = search.page
        } catch {
            guard !Task.isCancelled, request == search else { return }
            message = error.localizedDescription
        }
        request = nil
    }
}

private struct MatchLabel: View {
    let match: VNDBArtwork.Match

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(match.title).font(.headline)
            if let original = match.original { Text(original).font(.subheadline).foregroundStyle(.secondary) }
            Text([match.released, match.id].compactMap { $0 }.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct CoverThumbnail: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        Color.secondary.opacity(0.12)
            .frame(width: 60, height: 90)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFit() }
                else { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
            .clipShape(.rect(cornerRadius: 6))
            .accessibilityHidden(true)
            .task(id: url) {
                if image == nil, let data = try? await VNDBArtwork.jpeg(from: url, thumbnail: true), !Task.isCancelled {
                    image = UIImage(data: data)
                }
            }
    }
}

private struct CoverPreview: View {
    let gameID: UUID
    let match: VNDBArtwork.Match
    let finish: () -> Void
    @State private var cover: Data?
    @State private var errorMessage: String?
    @State private var retry = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let cover, let image = UIImage(data: cover) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 14))
                        .shadow(color: .black.opacity(0.3), radius: 12, y: 5)
                        .frame(maxWidth: 320, maxHeight: 430)
                        .accessibilityLabel("Cover for \(match.title)")
                } else if errorMessage == nil {
                    ProgressView("Loading cover…").frame(height: 260)
                }
                MatchLabel(match: match).frame(maxWidth: .infinity, alignment: .leading)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.secondary)
                    if cover == nil {
                        Button("Try Again", systemImage: "arrow.clockwise") { retry += 1 }
                    }
                }
                if let url = URL(string: "https://vndb.org/\(match.id)") {
                    Link("View on VNDB", destination: url).font(.subheadline)
                }
            }
            .frame(maxWidth: 440)
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) {
            if let cover {
                Button {
                    do {
                        try LocalGameLibrary.shared.setCover(cover, vndbID: match.id, title: match.title, for: gameID)
                        finish()
                    } catch { errorMessage = error.localizedDescription }
                } label: {
                    Label("Use Title & Cover", systemImage: "checkmark").frame(maxWidth: 440)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding()
            }
        }
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: retry) {
            errorMessage = nil
            do { cover = try await VNDBArtwork.jpeg(from: match.cover) }
            catch { if !Task.isCancelled { errorMessage = error.localizedDescription } }
        }
    }
}
#endif
