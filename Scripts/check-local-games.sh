#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# macOS with Xcode. Optionally pass one trusted game folder or ZIP for a local
# smoke test. No game code runs and all copies go into a temporary directory.
set -euo pipefail
if [[ $# == 1 && $1 != /* ]]; then set -- "$PWD/$1"; fi
cd "$(dirname "$0")/.."
testdir=$(mktemp -d)
trap 'rm -rf "$testdir"' EXIT
python3 - "$testdir" <<'PY'
import pathlib, sys, zipfile

root = pathlib.Path(sys.argv[1])
header = b'XP3\r\n \n\x1a\x8bg\x01' + bytes(32)
folder = root / 'Novel'
folder.mkdir()
(folder / 'data.xp3').write_bytes(header)
(folder / 'game.exe').write_bytes(b'placeholder')
unsafe = root / 'Unsafe'
unsafe.mkdir()
(unsafe / 'data.xp3').symlink_to(folder / 'data.xp3')

def archive(name, files, compression=zipfile.ZIP_DEFLATED):
    with zipfile.ZipFile(root / name, 'w', compression=compression) as z:
        for path, data in files:
            z.writestr(path, data)

direct = [('data.xp3', header)]
archive('direct.zip', direct, zipfile.ZIP_STORED)
archive('wrapped.zip', [('Novel/data.xp3', header), ('Novel/game.exe', b'placeholder'),
                        ('__MACOSX/', b''), ('__MACOSX/Novel/', b''), ('__MACOSX/Novel/._x', b'skipped metadata')])
archive('multiple.zip', [('A/data.xp3', header), ('B/data.xp3', header)])
archive('patch.zip', [('patch.xp3', header)])
archive('bad-header.zip', [('data.xp3', b'bad')])
archive('escape.zip', direct + [('../escape', b'')])
archive('collision.zip', direct + [('Data.xp3', header)])
link = zipfile.ZipInfo('link')
link.external_attr = 0o120777 << 16
archive('linked.zip', direct + [(link, b'elsewhere')])
corrupt = (root / 'direct.zip').read_bytes().replace(header, header[:-1] + b'x')
(root / 'corrupt.zip').write_bytes(corrupt)
PY

# Include the real Ren'Py detector, omitting the iOS runtime bridge.
sources=App/Sources
sed '/^\/\/ MARK: - Runtime/,$d' "$sources/Engines/RenPyEngine.swift" > "$testdir/RenPy.swift"
cat > "$testdir/Check.swift" <<'SWIFT'
import Foundation

@main struct Check {
    @MainActor static func main() async throws {
        // Cover lookups can be tested offline with a synthetic Kana response.
        precondition(VNDBArtwork.entryID("https://vndb.org/v17") == "v17")
        precondition(VNDBArtwork.entryID("V18") == "v18")
        precondition(VNDBArtwork.entryID("Novel") == nil)
        let example = """
        {"more":false,"results":[
            {"id":"v17","title":"Novel","alttitle":"小説","titles":[{"lang":"en","title":"A Story"}],
             "released":"2021-06","developers":[{"name":"First"},{"name":"Second"}],"length":2,"length_minutes":740,
             "description":"[b]Hello[/b] [url=https://a.example/]there[/url].[spoiler]The [i]end[/i][/spoiler]\\n\\n\\n[From [url=https://b.example/]Site[/url]]",
             "image":{"url":"https://t.vndb.org/cv/11/11.jpg","sexual":0,"violence":0,"votecount":2}},
            {"id":"v18","title":"Missing","titles":[],"image":null},
            {"id":"v19","title":"Unrated","titles":[],"image":{"url":"https://t.vndb.org/cv/22/22.jpg","sexual":0,"violence":0,"votecount":0}},
            {"id":"v20","title":"Flagged","titles":[],"image":{"url":"https://t.vndb.org/cv/33/33.jpg","sexual":1,"violence":0,"votecount":5}},
            {"id":"v21","title":"Invalid","titles":[],"image":{"url":"https://invalid.example/cv/44/44.jpg","sexual":0,"violence":0,"votecount":1}}
        ]}
        """
        let page = try JSONDecoder().decode(VNDBArtwork.Page.self, from: Data(example.utf8))
        let matches = page.results.compactMap(\.match)
        precondition(matches.map(\.id) == ["v17"])
        precondition(matches.first?.title == "A Story" && matches.first?.original == "小説")
        let details = matches[0].details
        precondition(details.original == "小説" && details.developers == ["First", "Second"] && details.year == "2021")
        precondition(details.lengthText == "About 12 hours" && details.description == "Hello there.\n\n[From Site]")
        // Entries leave out most fields, and dates and lengths can be missing or vague.
        let sparse = page.results[1].details
        precondition(sparse.developers.isEmpty && sparse.year == nil && sparse.lengthText == nil && sparse.description == nil)
        func length(_ minutes: Int?, _ length: Int?) -> String? { VNDBArtwork.Details(id: "v1", minutes: minutes, length: length).lengthText }
        precondition(length(20, 1) == "Under an hour" && length(60, nil) == "About 1 hour" && length(0, 3) == "10 to 30 hours")
        precondition(VNDBArtwork.Details(id: "v1", released: "TBA").year == nil)
        // No spoiler gets through, nested, unclosed or in capitals. Other brackets are the author's.
        precondition(VNDBArtwork.plainText("a[SPOILER]b[spoiler]c[/spoiler]d[/SPOILER]e") == "ae")
        precondition(VNDBArtwork.plainText("Safe [spoiler]the rest") == "Safe" && VNDBArtwork.plainText("[spoiler]x[/spoiler]") == nil)
        precondition(VNDBArtwork.plainText("[/spoiler]a [note] [spoiler]b[/spoiler]") == "a [note]")
        let test = URL(filePath: CommandLine.arguments[1], directoryHint: .isDirectory)
        let root = test.appending(path: "Library", directoryHint: .isDirectory)
        let library = LocalGameLibrary(root: root)
        let fake = URL.shioriDocuments.appending(path: "Local Games/local-\(UUID())", directoryHint: .isDirectory)
        // Keep the full directory URL through the Files handoff, even for a
        // title with reserved characters. No query, fragment or double escaping.
        for folder in [fake, root.appending(path: "Games/1-花 100% #1?", directoryHint: .isDirectory)] {
            guard let link = folder.sharedDocumentsURL else { fatalError("Missing Files URL") }
            precondition(link.absoluteString == "shareddocuments:" + folder.absoluteString.dropFirst("file:".count))
            precondition(link.path == folder.path && link.hasDirectoryPath)
        }
        let fm = FileManager.default
        let direct = try await library.importGame(from: test.appending(path: "Novel"))
        let wrapped = try await library.importGame(from: test.appending(path: "wrapped.zip"))
        precondition(direct.name == "Novel" && wrapped.name == direct.name && direct.id != wrapped.id)
        precondition(fm.fileExists(atPath: wrapped.folder.appending(path: "base/game.exe").path))
        let save = wrapped.folder.appending(path: "saves/bookmark")
        try Data([1]).write(to: save)
        let stored = try await library.importGame(from: test.appending(path: "direct.zip"))
        try library.remove(stored)
        let reloaded = LocalGameLibrary(root: root)
        precondition(Set(reloaded.games) == Set([direct, wrapped]))
        precondition(direct.sizeBytes == 54 && wrapped.sizeBytes == direct.sizeBytes)
        // A title.txt-only install from an older build remains playable and keeps its saves.
        try fm.removeItem(at: wrapped.folder.appending(path: "library.json"))
        let legacy = LocalGameLibrary(root: root)
        precondition(legacy.games.first { $0.id == wrapped.id }?.sizeBytes == nil)
        legacy.backfill(wrapped.id, size: wrapped.sizeBytes, latestSave: nil)
        precondition(Set(LocalGameLibrary(root: root).games) == Set([direct, wrapped]))
        try reloaded.setCover(Data([1, 2]), vndbID: "v17", title: "First", for: direct.id)
        precondition(reloaded.games.map(\.name) == ["First", "Novel"])
        let withCover = LocalGameLibrary(root: root)
        let first = withCover.games.first { $0.id == direct.id }!
        precondition(first.name == "First" && first.importName == "Novel")
        precondition(first.matches("firST") && first.matches("nov") && !first.matches("Second"))
        precondition(first.id == direct.id && first.folder == direct.folder)
        precondition(first.artwork?.vndbID == "v17" && first.coverURL?.isFileURL == true)
        precondition(withCover.games.first { $0.id == wrapped.id }?.coverURL == nil)
        // Details belong to one match: kept across launches, dropped when it changes.
        let notes = first.folder.appending(path: "vndb.json")
        precondition(first.details == nil && !fm.fileExists(atPath: notes.path))
        try reloaded.setDetails(sparse, for: direct.id)
        precondition(reloaded.games.allSatisfy { $0.details == nil })
        try reloaded.setDetails(details, for: direct.id)
        precondition(LocalGameLibrary(root: root).games.first { $0.id == direct.id }?.details == details)
        try Data("{".utf8).write(to: notes)
        precondition(LocalGameLibrary(root: root).games.first { $0.id == direct.id }?.name == "First")
        try reloaded.setCover(Data([3]), vndbID: "v18", title: "Second", for: direct.id)
        precondition(reloaded.games.allSatisfy { $0.details == nil } && !fm.fileExists(atPath: notes.path))
        try reloaded.setCover(Data([3]), vndbID: "v17", title: "First", details: details, for: direct.id)
        precondition(LocalGameLibrary(root: root).games.first { $0.id == direct.id }?.details == details)
        try reloaded.setCover(Data([3]), vndbID: "v18", title: "Second", details: details, for: direct.id)
        precondition(reloaded.games.allSatisfy { $0.details == nil } && !fm.fileExists(atPath: notes.path))
        precondition(reloaded.games.map(\.name) == ["Novel", "Second"])
        precondition(!fm.fileExists(atPath: first.coverURL!.path))
        let second = reloaded.games.first { $0.id == direct.id }!.coverURL!
        do {
            try reloaded.setCover(Data([4]), vndbID: "v19", title: String(repeating: "a", count: 5000), for: direct.id)
            fatalError("Expected an oversized metadata write to fail")
        } catch { precondition(fm.fileExists(atPath: second.path)) }
        reloaded.recordLaunch(direct.id)
        let picked = LocalGameLibrary(root: root)
        precondition(picked.games.last?.artwork?.vndbID == "v18" && picked.games.last?.name == "Second")
        try reloaded.removeCover(for: direct.id)
        precondition(!fm.fileExists(atPath: second.path))
        let reset = LocalGameLibrary(root: root).games.first { $0.id == direct.id }!
        precondition(reset.coverURL == nil && reset.name == direct.name && !reset.matches("Second"))
        precondition(reset.lastPlayed != nil && reloaded.games.allSatisfy { $0.name == "Novel" })
        reloaded.removeFromContinuePlaying(direct.id)
        let history = LocalGameLibrary(root: root)
        precondition(history.games.first { $0.id == direct.id }?.removedFromContinuePlaying == true)
        precondition(history.games.first { $0.id == wrapped.id }?.lastPlayed == nil)
        history.recordLaunch(direct.id)
        let played = LocalGameLibrary(root: root).games.first { $0.id == direct.id }
        precondition(played?.lastPlayed != nil && played?.removedFromContinuePlaying == false)
        try history.remove(direct)
        do {
            try history.setCover(Data([1]), vndbID: "v17", title: "Stale", for: direct.id)
            fatalError("Recreated a deleted game")
        } catch { precondition(!fm.fileExists(atPath: direct.folder.path)) }
        precondition(fm.fileExists(atPath: save.path))
        for path in ["Unsafe", "multiple.zip", "patch.zip", "bad-header.zip", "escape.zip", "collision.zip", "linked.zip", "corrupt.zip"] {
            do {
                try await reloaded.importGame(from: test.appending(path: path))
                fatalError("Unexpectedly accepted \(path)")
            } catch { precondition(reloaded.progress == nil) }
        }
        // A restored phone brings the folder back without the game's files. Putting them back
        // keeps this copy's identity, saves, history and artwork.
        let base = wrapped.folder.appending(path: "base")
        // A fresh URL each time: a URL caches the values it has read.
        func isExcluded() -> Bool {
            let url = wrapped.folder.appending(path: "base")
            return (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup) == true
        }
        precondition(isExcluded())
        let moved = LocalGameLibrary(root: root)
        moved.recordLaunch(wrapped.id)
        try moved.setCover(Data([5]), vndbID: "v17", title: "Moved", for: wrapped.id)
        let before = moved.games[0]
        precondition(!before.filesMissing)
        try fm.removeItem(at: base)
        moved.refreshFiles()
        precondition(moved.games[0].filesMissing && LocalGameLibrary(root: root).games[0].filesMissing)
        // A failed or cancelled attempt changes nothing, and leftovers don't count as the game.
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        try Data([6]).write(to: base.appending(path: "leftover"))
        do {
            try await moved.restoreFiles(of: wrapped.id, from: test.appending(path: "bad-header.zip"))
            fatalError("Restored an invalid game")
        } catch { precondition(moved.restoring == nil && moved.progress == nil && moved.games[0].filesMissing) }
        let cancelled = Task { try await moved.restoreFiles(of: wrapped.id, from: test.appending(path: "wrapped.zip")) }
        cancelled.cancel()
        do { try await cancelled.value; fatalError("Restored after cancellation") } catch is CancellationError {}
        precondition(fm.fileExists(atPath: base.appending(path: "leftover").path))
        try await moved.restoreFiles(of: wrapped.id, from: test.appending(path: "wrapped.zip"))
        precondition(moved.games == [before] && LocalGameLibrary(root: root).games.map(\.id) == [wrapped.id])
        precondition(fm.fileExists(atPath: base.appending(path: "game.exe").path))
        precondition(!fm.fileExists(atPath: base.appending(path: "leftover").path))
        precondition((try? Data(contentsOf: save)) == Data([1]) && isExcluded())
        // Files copied back from outside Shiori count too, and are kept out of backups.
        try fm.removeItem(at: base)
        moved.refreshFiles()
        try fm.copyItem(at: test.appending(path: "Novel"), to: base)
        precondition(!isExcluded())
        moved.refreshFiles()
        precondition(moved.games == [before] && isExcluded())
        try moved.removeCover(for: wrapped.id)

        // Erasing starts the game afresh, with a copy in its folder. Twice in a second is fine.
        let saves = wrapped.folder.appending(path: "saves"), erased = wrapped.folder.appending(path: "erased-saves")
        let now = Date()
        try moved.eraseSaves(of: wrapped.id, now: now)
        precondition((try? fm.contentsOfDirectory(atPath: saves.path)) == [])
        try moved.eraseSaves(of: wrapped.id, now: now)
        precondition((try? fm.contentsOfDirectory(atPath: erased.path))?.count == 1)
        try Data([2]).write(to: save)
        try moved.eraseSaves(of: wrapped.id, now: now)
        let copies = try fm.contentsOfDirectory(at: erased, includingPropertiesForKeys: nil)
        precondition(Set(copies.compactMap { try? Data(contentsOf: $0.appending(path: "bookmark")) }) == [Data([1]), Data([2])])
        precondition(LocalGameLibrary(root: root).games.map(\.id) == [wrapped.id])
        try Data([1]).write(to: save)

        let task = Task { try await reloaded.importGame(from: test.appending(path: "direct.zip")) }
        task.cancel()
        do { _ = try await task.value; fatalError("Imported after cancellation") } catch is CancellationError {}
        precondition(LocalGameLibrary(root: root).games.map(\.id) == [wrapped.id])
        print("Local imports passed. Folder, ZIP, wrapper, isolated history and saves, metadata migration, VNDB filtering, title, cover and details replacement, search and reset, missing files restored, saves erased, deletion, invalid input and cancellation.")
        if CommandLine.arguments.count == 3 {
            let game = try await reloaded.importGame(from: URL(filePath: CommandLine.arguments[2]))
            precondition(LocalGameLibrary(root: root).games.contains(game))
            print("Local sample passed including reload.")
        }
    }
}
SWIFT
xcrun swiftc -swift-version 6 -O "$sources"/Engines/{UnityLayout,VNEngine}.swift \
    "$sources/DesignSystem/AppFolders.swift" "$sources/Patches/ZipExtractor.swift" \
    "$sources/Collections/VNDBClient.swift" "$sources/Artwork/VNDBArtwork.swift" \
    "$sources/LocalGames/LocalGameLibrary.swift" "$testdir/RenPy.swift" "$testdir/Check.swift" -o "$testdir/check"
"$testdir/check" "$testdir" "$@"
