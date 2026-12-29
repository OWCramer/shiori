// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// Import a local game or add an owned Steam game to Visual Novels by hand.
struct AddVisualNovelView: View {
    let onImported: (LocalGame) -> Void
    @Environment(SteamModel.self) private var steam
    @Environment(LibraryCuration.self) private var curation
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var errorMessage: String?

    private var candidates: [LibraryGame] {
        steam.library
            .filter { !curation.isVisualNovel($0) }
            .filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        // Files being put back into a game (LocalGameRestoreView) don't hold this sheet open.
        let importing = LocalGameLibrary.shared.progress != nil && LocalGameLibrary.shared.restoring == nil
        NavigationStack {
            Group {
                if steam.hasAccount {
                    mixedLibrary(importing: importing)
                } else {
                    List { importSection }
                }
            }
            .localGameAlert($errorMessage)
            .navigationTitle(steam.hasAccount ? "Add to Visual Novels" : "Import Game")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .disabled(importing)
                }
            }
        }
        .interactiveDismissDisabled(importing)
    }

    private var importSection: some View {
        LocalGameImportSection(errorMessage: $errorMessage, onImported: onImported)
    }

    private func mixedLibrary(importing: Bool) -> some View {
        let candidates = candidates
        return List {
            if query.isEmpty || importing { importSection }
            if !candidates.isEmpty {
                Section("From Steam") {
                    ForEach(candidates) { game in
                        row(game)
                    }
                }
            }
        }
        .overlay {
            if !query.isEmpty, candidates.isEmpty, !importing {
                ContentUnavailableView.search(text: query)
            }
        }
        .alwaysSearchable(text: $query, prompt: "Your Steam games")
    }

    private func row(_ game: LibraryGame) -> some View {
        Button {
            withAnimation { curation.add(game) }
        } label: {
            HStack(spacing: 12) {
                CapsuleArt(game: game)
                    .frame(width: 36)
                    .clipShape(.rect(cornerRadius: 4))
                Text(game.name).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "plus.circle.fill").foregroundStyle(.tint)
            }
        }
    }
}
#endif
