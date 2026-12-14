// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

/// Local games remain available from the sign-in screen without a Steam account.
struct LocalGamesView: View {
    @Environment(GameLibrary.self) private var games
    private let library = LocalGameLibrary.shared
    @State private var removing: LocalGame?
    @State private var imported: LocalGame?
    @State private var choosingMatch: LocalGame?
    @State private var errorMessage: String?

    var body: some View {
        List {
            LocalGameImportSection(errorMessage: $errorMessage) { imported = $0 }
            if !library.games.isEmpty {
                Section {
                    ForEach(library.games) { game in
                        HStack(spacing: 12) {
                            LocalGameCover(game: game)
                                .frame(width: 44)
                                .clipShape(.rect(cornerRadius: 5))
                            VStack(alignment: .leading, spacing: 4) {
                                Button { games.playLocal(game) } label: {
                                    HStack {
                                        Text(game.name).font(.headline).foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.tint)
                                    }
                                    .frame(minHeight: 34)
                                    .contentShape(.rect)
                                }
                                .accessibilityLabel("Play \(game.name)")
                                .disabled(!games.canPlayLocal(game))
                                Button { choosingMatch = game } label: {
                                    LocalGameMatchLabel(game: game)
                                        .font(.subheadline)
                                        .frame(minHeight: 32)
                                }
                                .accessibilityLabel(game.artwork == nil
                                    ? "Find title and cover for \(game.name)"
                                    : "Change title and cover for \(game.name)")
                            }
                        }
                        .buttonStyle(.borderless)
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
        .sheet(item: $imported) { LocalArtworkPicker(game: $0, afterImport: true) }
        .sheet(item: $choosingMatch) { LocalArtworkPicker(game: $0) }
        .navigationBarBackButtonHidden(library.progress != nil)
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
        .localGameAlert($errorMessage)
    }
}

/// Shared by the library’s Add sheet and the signed-out list. Import never launches a game.
struct LocalGameImportSection: View {
    @Binding var errorMessage: String?
    let onImported: (LocalGame) -> Void
    private let library = LocalGameLibrary.shared
    @State private var picking = false
    @State private var type: UTType = .folder
    @State private var importing: Task<Void, Never>?

    var body: some View {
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
            Text("Choose a game you own. Only play games from sources you trust. Their scripts can access Shiori’s files and saved credentials.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [type]) { result in
            switch result {
            case .success(let url): startImport(url)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
    }

    private func pick(_ type: UTType) {
        self.type = type
        picking = true
    }

    private func startImport(_ url: URL) {
        importing = Task {
            defer { importing = nil }
            do {
                let game = try await library.importGame(from: url)
                onImported(game)
            } catch is CancellationError {}
            catch { if !Task.isCancelled { errorMessage = error.localizedDescription } }
        }
    }
}

extension View {
    /// Keep errors on the list even if a Steam search hides the import section.
    func localGameAlert(_ message: Binding<String?>) -> some View {
        alert("Local Games", isPresented: Binding(get: { message.wrappedValue != nil },
                                                 set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
#endif
