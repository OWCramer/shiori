// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import Foundation

/// The library joins the two sources only for display. The Steam cache, ownership,
/// collections and cloud services still accept just Steam games and their app IDs.
enum LibraryTitle: Identifiable, Hashable {
    case steam(LibraryGame)
    case local(LocalGame)

    var id: String {
        switch self {
        case let .steam(game): "game-\(game.appID)"
        case let .local(game): "local-\(game.id)"
        }
    }

    var name: String {
        switch self {
        case let .steam(game): game.name
        case let .local(game): game.name
        }
    }

    var steamID: UInt32? {
        if case let .steam(game) = self { game.appID } else { nil }
    }

    func matches(_ query: String) -> Bool {
        switch self {
        case let .steam(game): game.name.localizedCaseInsensitiveContains(query) || String(game.appID) == query
        case let .local(game): game.matches(query)
        }
    }

    @MainActor
    func lastActivity(_ history: PlayHistory) -> PlayHistory.Activity? {
        switch self {
        case let .steam(game): history.lastActivity(game.appID)
        case let .local(game): game.lastPlayed.map { .init(date: $0, kind: .played) }
        }
    }

    /// Steam already returns a name-sorted library. Only re-sort when mixing in imports.
    static func merging(_ steam: [LibraryGame], with local: [LocalGame]) -> [LibraryTitle] {
        var result = steam.map(Self.steam)
        if !local.isEmpty {
            result += local.map(Self.local)
            result.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
        return result
    }
}

/// A game in a library tab with what the filters need about it, worked out once per update.
struct LibraryEntry: Identifiable {
    let game: LibraryTitle
    let traits: GameTraits
    let isDownloaded: Bool
    var id: String { game.id }
    var source: LibraryFilters.Source { game.steamID == nil ? .local : .steam }
}
#endif
