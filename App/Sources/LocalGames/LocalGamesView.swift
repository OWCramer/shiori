// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

/// Both local and connected libraries use this import flow. Import never launches a game.
struct LocalGameImportSection: View {
    @Binding var errorMessage: String?
    let onImported: (LocalGame) -> Void
    private let library = LocalGameLibrary.shared
    @State private var picking = false
    @State private var type: UTType = .folder

    var body: some View {
        Section {
            if let progress = library.progress {
                ProgressView(value: progress) { Text(library.restoring == nil ? "Importing…" : "Restoring a game’s files…") }
                Button(library.restoring == nil ? "Cancel Import" : "Cancel", role: .cancel) { library.cancelImport() }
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
        Task {
            do {
                let game = try await library.importGame(from: url)
                onImported(game)
            } catch is CancellationError {}
            catch { errorMessage = error.localizedDescription }
        }
    }
}

/// In place of Play on the page of a game whose files are gone (LocalGame.filesMissing).
struct LocalGameRestoreView: View {
    let game: LocalGame
    private let library = LocalGameLibrary.shared
    @State private var picking = false
    @State private var type: UTType = .folder
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 12) {
            if library.restoring == game.id, let progress = library.progress {
                ProgressView(value: progress) { Text("Restoring game files…") }
                Button("Cancel", role: .cancel) { library.cancelImport() }
                    .buttonStyle(.glass)
            } else {
                Menu {
                    Button("Choose Folder", systemImage: "folder") { pick(.folder) }
                    Button("Choose ZIP File", systemImage: "doc.zipper") { pick(.zip) }
                } label: {
                    GameActionLabel(title: "Restore Game Files", systemImage: "arrow.down.doc.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(library.progress != nil)
            }
            Text("The game’s files aren’t on this device. Backups and transfers to a new device keep your saves, not the game itself. Choose the same game again to pick up where you left off.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [type]) { result in
            switch result {
            case .success(let url): restore(from: url)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
        .localGameAlert($errorMessage)
    }

    private func pick(_ type: UTType) {
        self.type = type
        picking = true
    }

    private func restore(from url: URL) {
        Task {
            do { try await library.restoreFiles(of: game.id, from: url) }
            catch is CancellationError {}
            catch { errorMessage = error.localizedDescription }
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
