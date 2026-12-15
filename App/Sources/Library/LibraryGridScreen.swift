// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// A grid of games, sorted and filtered: the Visual Novels and Installed tabs, and on iPad's
/// sidebar Recently Played and each engine.
struct LibraryGridScreen: View {
    let section: LibrarySection
    @Environment(SteamModel.self) private var steam
    @Environment(GameLibrary.self) private var games
    @Environment(LibraryCuration.self) private var curation
    @Environment(EngineScanStore.self) private var engineScans
    @Environment(CompatibilityStore.self) private var compatibility
    @Environment(ShellModel.self) private var shell
    @Environment(LibraryCollections.self) private var collections
    @AppStorage private var sort: LibrarySort
    /// Collections as stacked tiles, or every game on its own.
    @AppStorage private var grouped: Bool
    @State private var filters: LibraryFilters
    @State private var path: [LibraryRoute] = []

    init(section: LibrarySection) {
        self.section = section
        _sort = AppStorage(wrappedValue: section == .recentlyPlayed ? .recent : .name, "librarySort.\(section.storageKey)")
        _grouped = AppStorage(wrappedValue: true, "libraryGrouped.\(section.storageKey)")
        _filters = State(initialValue: LibraryFilters.load(section))
    }

    /// The section's games, before filtering, in the chosen order.
    private var entries: [LibraryEntry] {
        let history = PlayHistory.shared
        var traitsCache: [UInt32: GameTraits] = [:]
        func traits(_ game: LibraryGame) -> GameTraits {
            if let known = traitsCache[game.appID] { return known }
            let found = GameTraits(game, games: games, engineScans: engineScans, compatibility: compatibility)
            traitsCache[game.appID] = found
            return found
        }
        let inSection = steam.library.filter { game in
            section.contains(game, traits: traits(game), games: games, curation: curation, history: history)
        }
        // Recently Played is always newest first.
        let order = section == .recentlyPlayed ? .recent : sort
        let local = LocalGameLibrary.shared.games.filter { section.contains($0) }
        let titles = LibraryTitle.merging(inSection, with: local)
        return order.sorted(titles, lastActivity: { $0.lastActivity(history)?.date }, size: size(of:)).map { title in
            switch title {
            case let .steam(game):
                LibraryEntry(game: title, traits: traits(game), isDownloaded: games.isOnDevice(game.appID))
            case let .local(game):
                LibraryEntry(game: title, traits: GameTraits(local: game), isDownloaded: true)
            }
        }
    }

    private func size(of title: LibraryTitle) -> UInt64 {
        switch title {
        case let .steam(game): games.record(for: game.appID)?.sizeBytes ?? game.estimatedSize ?? 0
        case let .local(game): game.sizeBytes ?? 0
        }
    }

    /// Local imports all share the same filter traits. Keep the mixed library’s
    /// saved filters intact, including a Steam-only selection, until Steam returns.
    private var filtering: Bool { steam.hasAccount && filters.isActive }

    /// What a collection opened from here shows: Installed's downloaded games, or a filtered
    /// grid's games; everything otherwise.
    private func collectionScope(shown: [LibraryTitle]) -> CollectionScope? {
        if filtering { return .games(Set(shown.compactMap(\.steamID))) }
        return section == .installed ? .downloaded : nil
    }

    /// The Visual Novels and Installed tabs can stack collections.
    private var offersGrouping: Bool { steam.hasAccount && (section == .visualNovels || section == .installed) }

    var body: some View {
        let _ = RenderProbe.hit("LibraryGridScreen")
        let entries = entries
        let filtered = filtering ? entries.filter { filters.admits($0.traits, isDownloaded: $0.isDownloaded, from: $0.source) } : entries
        let shown = filtered.map(\.game)
        let items = offersGrouping && grouped ? LibraryGridItem.grouping(shown, collections: collections) : shown.map(LibraryGridItem.game)
        LibraryStack(path: $path, importTab: section.shellTab) {
            ScrollView {
                if steam.hasAccount, let error = steam.libraryError {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .padding(.horizontal, ShowcaseMetrics.margin)
                }
                LibraryGrid(items: items)
                    .padding(.vertical, 8)
                    .environment(\.collectionScope, collectionScope(shown: shown))
            }
            .frame(maxWidth: .infinity)
            .overlay {
                if shown.isEmpty {
                    if filtering, !entries.isEmpty {
                        LibraryFilteredEmpty(filters: $filters, total: entries.count)
                    } else {
                        LibraryGridPlaceholder(section: section)
                    }
                }
            }
            .refreshable { await steam.loadLibrary() }
            .navigationTitle(section.title)
            .navigationSubtitle(subtitle(shown: shown.count, total: entries.count))
            .libraryDestinations()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { ConnectionStatus() }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if steam.hasAccount {
                        LibraryFilterMenu(filters: $filters, entries: entries, showsDownload: section != .installed)
                    }
                    if section != .recentlyPlayed {
                        Menu("Sort", systemImage: "arrow.up.arrow.down") {
                            Picker("Sort By", selection: $sort) {
                                ForEach(LibrarySort.allCases) { Text($0.rawValue).tag($0) }
                            }
                            if offersGrouping {
                                Section {
                                    Toggle("Group Collections", systemImage: "square.stack", isOn: $grouped)
                                }
                            }
                        }
                    }
                    if section == .visualNovels {
                        Button("Add to Visual Novels", systemImage: "plus", action: shell.addGame)
                    }
                    SettingsButton()
                }
            }
            .onChange(of: filters) { _, filters in filters.save(section) }
            #if DEBUG
            // `-ShioriOpenCollection <id>` (with -ShioriTab visualNovels) opens a collection's page.
            .task(id: collections.collections.count) {
                if section == .visualNovels, path.isEmpty, let id = UserDefaults.standard.string(forKey: "ShioriOpenCollection"),
                   collections.collection(id: id) != nil {
                    // `-ShioriCollectionScope downloaded` opens it as from Installed.
                    let downloaded = UserDefaults.standard.string(forKey: "ShioriCollectionScope") == "downloaded"
                    path = [.collection(id, scope: downloaded ? .downloaded : nil)]
                }
            }
            #endif
        }
    }

    /// "80 games", or "12 of 80 games" while filtered.
    private func subtitle(shown: Int, total: Int) -> String {
        guard total > 0 else { return "" }
        let games = "\(total) game\(total == 1 ? "" : "s")"
        return filtering ? "\(shown) of \(games)" : games
    }
}
#endif
