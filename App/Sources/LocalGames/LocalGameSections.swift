// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// What the novel is, from the VNDB entry the player chose. Without one, the way to choose it.
struct LocalGameAboutSection: View {
    let game: LocalGame
    @Environment(ShellModel.self) private var shell
    @State private var loading = false
    @State private var errorMessage: String?

    var body: some View {
        GamePageSection(title: "About", footer: footer) {
            if let details = game.details {
                if let description = details.description {
                    GamePageRow { ExpandableText(text: description) }
                }
                if let original = details.original, original != game.name {
                    GamePageValueRow(title: "Original title", value: original)
                }
                if let length = details.lengthText {
                    GamePageValueRow(title: "Length", value: length)
                }
            } else if game.artwork != nil {
                GamePageRow {
                    Button(action: load) {
                        HStack {
                            Label("Get Details from VNDB", systemImage: "arrow.down.circle")
                            Spacer()
                            if loading { ProgressView() }
                        }
                        .contentShape(.rect)
                    }
                    .disabled(loading)
                }
            } else {
                GamePageRow {
                    Button { shell.matchingLocalGame = game } label: {
                        Label("Find on VNDB", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                }
            }
            if let artwork = game.artwork, let url = URL(string: "https://vndb.org/\(artwork.vndbID)") {
                GamePageRow {
                    Link(destination: url) {
                        HStack {
                            Text("View on VNDB")
                            Spacer()
                            Image(systemName: "arrow.up.right").accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                }
            }
        }
        .localGameAlert($errorMessage)
    }

    private var footer: String? {
        if game.artwork == nil { return "Add the title, cover and a description. Shiori contacts VNDB only when you search." }
        return game.details == nil ? "Adds the developer, length and description to this page." : nil
    }

    private func load() {
        guard let id = game.artwork?.vndbID else { return }
        loading = true
        Task {
            defer { loading = false }
            do { try LocalGameLibrary.shared.setDetails(try await VNDBArtwork.details(id: id), for: game.id) }
            catch { errorMessage = error.localizedDescription }
        }
    }
}

/// The player's progress. These saves never sync, so there is only this device's copy.
struct LocalGameSavesSection: View {
    let game: LocalGame
    let saves: SaveInventory
    let onErased: () -> Void
    @Environment(GameLibrary.self) private var games
    @State private var confirmingErase = false
    @State private var errorMessage: String?

    var body: some View {
        GamePageSection(title: "Saves", footer: "Saves stay on this device and in its backups. Shiori doesn’t sync them.") {
            if let latest = saves.latest {
                GamePageValueRow(title: "Last saved", value: latest.formatted(.relative(presentation: .named)))
            }
            GamePageValueRow(title: "Saves", value: saves.slots == 0 ? "None yet" : saves.slots.formatted())
            GamePageRow {
                Button("Erase Saves", systemImage: "trash", role: .destructive) { confirmingErase = true }
                    .disabled(games.kirikiriSession?.folder == game.folder)
            }
        }
        .confirmationDialog("Erase saves for \(game.name)?", isPresented: $confirmingErase, titleVisibility: .visible) {
            Button("Erase Saves", role: .destructive, action: erase)
        } message: {
            Text("The game starts afresh, without its saves, settings and read text. A copy stays in its folder, in erased-saves, until you delete the game.")
        }
        .localGameAlert($errorMessage)
    }

    private func erase() {
        guard games.kirikiriSession?.folder != game.folder else { return }
        do { try LocalGameLibrary.shared.eraseSaves(of: game.id) } catch { errorMessage = error.localizedDescription }
        onErased()
    }
}

/// This import's files, and removing them.
struct LocalGameFilesSection: View {
    let game: LocalGame
    let delete: () -> Void
    @Environment(GameLibrary.self) private var games

    var body: some View {
        GamePageSection(title: "Files") {
            if game.filesMissing {
                GamePageValueRow(title: "Size", value: "Not on this device", valueStyle: .orange)
            } else if let size = game.sizeBytes {
                GamePageValueRow(title: "Size", value: size.formatted(.byteCount(style: .file)))
            }
            GamePageValueRow(title: "Engine", value: EngineDetection.displayName(for: game.engine))
            GamePageValueRow(title: "Imported", value: game.installedAt.formatted(date: .abbreviated, time: .omitted),
                             detail: game.name == game.importName ? nil : "From “\(game.importName)”")
            GameFolderRow(folder: game.folder)
            GamePageRow {
                Button("Delete Game and Saves", systemImage: "trash", role: .destructive, action: delete)
                    .disabled(games.kirikiriSession?.folder == game.folder || LocalGameLibrary.shared.restoring == game.id)
            }
        }
    }
}

/// A few lines of a longer text, with More when some of it is hidden.
private struct ExpandableText: View {
    let text: String
    @State private var expanded = false
    @State private var shownHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text)
                .lineLimit(expanded ? nil : 4)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
                .background(alignment: .top) {
                    Text(text)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .accessibilityHidden(true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                }
            if expanded || fullHeight > shownHeight + 1 {
                Button { withAnimation { expanded.toggle() } } label: {
                    Text(expanded ? "Less" : "More")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .accessibilityLabel(expanded ? "Show less of the description" : "Show the whole description")
            }
        }
        .padding(.top, 8)
        .padding(.bottom, expanded || fullHeight > shownHeight + 1 ? 0 : 8)
    }
}
#endif
