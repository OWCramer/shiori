// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import Foundation

/// Everything Home shows, worked out from the library in one pass.
@MainActor
struct HomeShelves {
    /// The game leading Home: last played or saved, else the newest playable download.
    var featured: LibraryTitle?
    /// Downloaded games played or saved, newest first (without the featured one).
    var continuePlaying: [LibraryTitle] = []
    var downloading: [LibraryGame] = []
    /// Downloaded, playable, never started: newest download first.
    var readyToPlay: [LibraryTitle] = []
    /// Visual novels not downloaded whose engine scan says they play.
    var playsInShiori: [LibraryGame] = []
    var visualNovels: [LibraryTitle] = []

    var isEmpty: Bool { featured == nil && visualNovels.isEmpty && downloading.isEmpty }

    /// Continue Playing shows at most this many (after the hero).
    static let continueLimit = 10

    private struct Installed {
        let game: LibraryTitle
        let installedAt: Date
        let playable: Bool
        let lastActivity: Date?
        let continuing: Bool
    }

    init(library: [LibraryGame], local: [LocalGame], games: GameLibrary, curation: LibraryCuration,
         engineScans: EngineScanStore, history: PlayHistory) {
        var installed: [Installed] = []
        for game in library {
            guard let record = games.record(for: game.appID) else { continue }
            installed.append(Installed(game: .steam(game), installedAt: record.installedAt,
                                       playable: games.playBlocker(appID: game.appID) == nil,
                                       lastActivity: history.lastActivity(game.appID)?.date,
                                       continuing: history.isContinuing(game.appID)))
        }
        // Without its files a game can't play; its page, in Visual Novels, says how to put them back.
        for game in local where !game.filesMissing {
            installed.append(Installed(game: .local(game), installedAt: game.installedAt, playable: true,
                                       lastActivity: game.lastPlayed,
                                       continuing: game.lastPlayed != nil && !game.removedFromContinuePlaying))
        }

        // Games removed from Continue Playing stay off it (and off the hero) until played again.
        let active = installed.filter(\.continuing)
            .sorted { ($0.lastActivity ?? .distantPast) > ($1.lastActivity ?? .distantPast) }
            .map(\.game)
        let unplayed = installed.filter { $0.playable && $0.lastActivity == nil }
            .sorted { $0.installedAt > $1.installedAt }
            .map(\.game)
        featured = active.first ?? unplayed.first
        #if DEBUG
        // '-ShioriHomeGame <appid>' leads Home with that game.
        let requested = UserDefaults.standard.integer(forKey: "ShioriHomeGame")
        if requested != 0, let game = library.first(where: { $0.appID == requested }) { featured = .steam(game) }
        #endif
        continuePlaying = Array(active.filter { $0.id != featured?.id }.prefix(Self.continueLimit))
        readyToPlay = unplayed.filter { $0.id != featured?.id }

        let byID = Dictionary(library.map { ($0.appID, $0) }, uniquingKeysWith: { first, _ in first })
        downloading = games.downloadItems.compactMap { byID[$0] }

        let steamNovels = library.filter { curation.isVisualNovel($0) }
        visualNovels = LibraryTitle.merging(steamNovels, with: local)
        playsInShiori = steamNovels.filter { game in
            guard !games.isOnDevice(game.appID),
                  let scan = engineScans.result(for: game.appID), scan.error == nil else { return false }
            return Playability(scan.engine, appID: game.appID) == .playable || scan.playableBranch != nil
        }
    }
}
#endif
