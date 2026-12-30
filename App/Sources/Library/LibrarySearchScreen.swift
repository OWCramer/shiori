// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// The Search tab: every imported or Steam game, by name or Steam app ID, visual novels first and
/// then the rest of the library. Before typing, the games played most recently.
struct LibrarySearchScreen: View {
    @Environment(SteamModel.self) private var steam
    @Environment(LibraryCuration.self) private var curation
    @State private var query = ""
    @State private var path: [LibraryRoute] = []

    private var matches: [LibraryTitle] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        let steamGames = steam.library.filter { LibraryTitle.steam($0).matches(query) }
        let local = LocalGameLibrary.shared.games.filter { LibraryTitle.local($0).matches(query) }
        return LibraryTitle.merging(steamGames, with: local)
    }

    /// Played or saved, newest first: a start before typing.
    private var recent: [LibraryTitle] {
        let history = PlayHistory.shared
        let titles = steam.library.map(LibraryTitle.steam) + LocalGameLibrary.shared.games.map(LibraryTitle.local)
        return titles
            .compactMap { game in game.lastActivity(history).map { (game, $0.date) } }
            .sorted { $0.1 > $1.1 }
            .prefix(12)
            .map(\.0)
    }

    private func isVisualNovel(_ title: LibraryTitle) -> Bool {
        switch title {
        case let .steam(game): curation.isVisualNovel(game)
        case .local: true
        }
    }

    var body: some View {
        let matches = matches
        let visualNovels = matches.filter { isVisualNovel($0) }
        let others = matches.filter { !isVisualNovel($0) }
        let recent = query.isEmpty ? recent : []
        LibraryStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: ShowcaseMetrics.shelfSpacing) {
                    if !recent.isEmpty {
                        LibrarySearchGroup(title: "Recently Played", games: recent)
                    }
                    if !visualNovels.isEmpty {
                        LibrarySearchGroup(title: "Visual Novels", games: visualNovels)
                    }
                    if !others.isEmpty {
                        LibrarySearchGroup(title: "Other Games", games: others)
                    }
                }
                .padding(.vertical, 8)
            }
            .overlay {
                if query.isEmpty, recent.isEmpty {
                    ContentUnavailableView("Search Your Library", systemImage: "magnifyingglass")
                } else if !query.isEmpty, matches.isEmpty {
                    ContentUnavailableView.search
                }
            }
            .navigationTitle("Search")
            .alwaysSearchable(text: $query, prompt: "Your games")
            .libraryDestinations()
        }
    }
}
#endif
