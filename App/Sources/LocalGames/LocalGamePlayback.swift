// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import Foundation

extension GameLibrary {
    func canPlayLocal(_ game: LocalGame) -> Bool {
        launching == nil && runningGameAppID == nil && kirikiriSession == nil &&
            LocalGameLibrary.shared.progress == nil &&
            LocalGameLibrary.shared.games.contains { $0.id == game.id && !$0.filesMissing }
    }

    func playLocal(_ game: LocalGame) {
        guard canPlayLocal(game) else { return }
        // Zero is the existing in-process session marker. The UUID folder identifies
        // this game's files and saves. No Steam launch, reporting or cloud sync.
        kirikiriSession = .init(appID: 0, folder: game.folder, cover: .init(title: game.name))
    }
}

extension LocalGameLibrary {
    /// Populate the size and play history of games imported before the library tracked
    /// them. Read file attributes off the main thread, never the game data itself.
    func backfillMetadata() async {
        for game in games where game.sizeBytes == nil && !game.filesMissing {
            let (size, latestSave) = await Task.detached(priority: .utility) {
                let size = Self.filesSize(in: game.folder.appending(path: "base"))
                let saves = SaveInventory.read(gameFolder: game.folder, engine: game.engine)
                return (size, saves.latest)
            }.value
            guard !Task.isCancelled else { return }
            backfill(game.id, size: size, latestSave: latestSave)
        }
    }

    private nonisolated static func filesSize(in folder: URL) -> UInt64? {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .fileResourceTypeKey]
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys)) else { return nil }
        var total: UInt64 = 0
        var count = 0
        for case let file as URL in files {
            count += 1
            guard count <= 100_000, let values = try? file.resourceValues(forKeys: keys) else { return nil }
            if values.fileResourceType == .regular, let bytes = values.fileSize {
                guard bytes >= 0, UInt64(bytes) <= (64 << 30) - total else { return nil }
                total += UInt64(bytes)
            }
        }
        return total
    }
}
#endif
