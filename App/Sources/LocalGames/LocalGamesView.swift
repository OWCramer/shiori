// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

/// A local collection is available both from sign-in and from the Home tab.
/// Import never runs a game's scripts. Play is a separate, explicit action.
struct LocalGamesView: View {
    @Environment(GameLibrary.self) private var games
    private let library = LocalGameLibrary.shared
    @State private var picking = false
    @State private var type: UTType = .folder
    @State private var importing: Task<Void, Never>?
    @State private var removing: LocalGame?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                if let progress = library.progress {
                    ProgressView(value: progress) { Text("Importing…") }
                    if let importing {
                        Button("Cancel Import", role: .cancel) { importing.cancel() }
                    }
                } else {
                    Button("Choose Folder", systemImage: "folder") { pick(.folder) }
                    Button("Choose ZIP File", systemImage: "doc.zipper") { pick(.zip) }
                }
            } header: {
                Text("Import from Files")
            } footer: {
                Text("Choose a KiriKiri game you own. Only play games from sources you trust. Their scripts can access Shiori’s files and saved credentials.")
            }

            if !library.games.isEmpty {
                Section {
                    ForEach(library.games) { game in
                        Button {
                            // Zero is the existing local session marker. The folder identifies
                            // the game and its saves. No Steam launch, reporting or cloud sync.
                            games.kirikiriSession = .init(appID: 0, folder: game.folder, cover: .init(title: game.name))
                        } label: {
                            HStack {
                                Text(game.name).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.tint)
                            }
                        }
                        .accessibilityLabel("Play \(game.name)")
                        .disabled(games.launching != nil || library.progress != nil || games.kirikiriSession != nil)
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Delete", systemImage: "trash", role: .destructive) { removing = game }
                        }
                    }
                } header: {
                    Text("On This Device")
                } footer: {
                    Text("Saves stay on this device. To leave a game, hold two fingers on the screen.")
                }
            }
        }
        .navigationTitle("Local Games")
        .fileImporter(isPresented: $picking, allowedContentTypes: [type]) { result in
            switch result {
            case .success(let url): startImport(url)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
        .alert("Delete Game and Saves?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
               presenting: removing) { game in
            Button("Delete", role: .destructive) {
                do { try library.remove(game) }
                catch { errorMessage = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) {}
        } message: { game in
            Text("This removes Shiori’s copy of \(game.name) and all its local saves.")
        }
        .alert("Local Games", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onDisappear { importing?.cancel() }
    }

    private func pick(_ type: UTType) {
        self.type = type
        picking = true
    }

    private func startImport(_ url: URL) {
        importing = Task {
            defer { importing = nil }
            do { _ = try await library.importGame(from: url) }
            catch is CancellationError {}
            catch { if !Task.isCancelled { errorMessage = error.localizedDescription } }
        }
    }
}
#endif
