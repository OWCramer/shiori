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
        let importing = LocalGameLibrary.shared.progress != nil
        let candidates = candidates
        NavigationStack {
            List {
                if query.isEmpty || importing {
                    LocalGameImportSection(errorMessage: $errorMessage) { game in
                        onImported(game)
                        dismiss()
                    }
                }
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
            .localGameAlert($errorMessage)
            .alwaysSearchable(text: $query, prompt: "Your Steam games")
            .navigationTitle("Add to Visual Novels")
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
