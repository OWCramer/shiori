// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if !os(tvOS)
import Foundation
import Observation

/// Local games keep their own identity and saves across Steam refreshes and sign-outs.
/// Derive paths from the container on each launch. iOS can move it on update.
struct LocalGame: Identifiable, Hashable, Sendable {
    let id: UUID
    let importName: String
    let folder: URL
    let installedAt: Date
    var sizeBytes: UInt64?
    var lastPlayed: Date?
    var removedFromContinuePlaying = false
    fileprivate(set) var artwork: Artwork?
    /// About the novel, from the same VNDB entry as `artwork`. Nil for a match made before
    /// Shiori kept these, until the player asks for them.
    fileprivate(set) var details: VNDBArtwork.Details?
    /// Game files stay out of backups, so a restored or transferred iPhone brings back the
    /// folder (saves, title, cover) without them. LocalGameLibrary.restoreFiles puts them back.
    fileprivate(set) var filesMissing = false

    /// Keep title.txt as the original name. Existing VNDB selections already store
    /// the matching title, so they also work offline without rewriting the import.
    var name: String {
        guard let title = artwork?.title.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else { return importName }
        return title
    }

    func matches(_ query: String) -> Bool {
        name.localizedCaseInsensitiveContains(query) || importName.localizedCaseInsensitiveContains(query)
    }

    static func byName(_ lhs: Self, _ rhs: Self) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }

    /// The file name is a fresh UUID, never a remote URL or a path supplied by metadata.
    struct Artwork: Codable, Hashable, Sendable {
        let id: UUID
        let vndbID: String
        let title: String
    }

    var coverURL: URL? {
        artwork.map { folder.appending(path: "cover-\($0.id.uuidString).jpg") }
    }

    fileprivate var base: URL { folder.appending(path: "base", directoryHint: .isDirectory) }

    /// Every import has data.xp3 at the root of `base`.
    fileprivate mutating func checkFiles() {
        let data = base.appending(path: "data.xp3")
        filesMissing = (try? data.resourceValues(forKeys: [.fileResourceTypeKey]).fileResourceType) != .regular
    }

    // Every import that passes validation today uses this engine.
    var engine: String { "kirikiri" }

    /// Kept beside this copy's saves, independent of the Steam account and synced history.
    private struct Metadata: Codable {
        var sizeBytes: UInt64?
        var lastPlayed: Date?
        var removedFromContinuePlaying: Bool
        var artwork: Artwork?
    }

    fileprivate mutating func loadMetadata() {
        let url = folder.appending(path: "library.json")
        guard let info = try? url.resourceValues(forKeys: [.fileResourceTypeKey, .fileSizeKey]),
              info.fileResourceType == .regular, (info.fileSize ?? 0) <= 4096,
              let data = try? Data(contentsOf: url),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data)
        else { return }
        sizeBytes = metadata.sizeBytes.flatMap { $0 <= 64 << 30 ? $0 : nil }
        lastPlayed = metadata.lastPlayed
        removedFromContinuePlaying = metadata.removedFromContinuePlaying
        if let stored = metadata.artwork, VNDBArtwork.validID(stored.vndbID) {
            artwork = stored
            guard let coverURL, let info = try? coverURL.resourceValues(forKeys: [.fileResourceTypeKey, .fileSizeKey]),
                  info.fileResourceType == .regular, let size = info.fileSize, (1...8_388_608).contains(size)
            else { artwork = nil; return }
            loadDetails()
        }
    }

    private var detailsURL: URL { folder.appending(path: "vndb.json") }

    /// In a file of their own: a description can be longer than library.json may be.
    private mutating func loadDetails() {
        guard let info = try? detailsURL.resourceValues(forKeys: [.fileResourceTypeKey, .fileSizeKey]),
              info.fileResourceType == .regular, (info.fileSize ?? 0) <= 65_536,
              let data = try? Data(contentsOf: detailsURL),
              let stored = try? JSONDecoder().decode(VNDBArtwork.Details.self, from: data),
              stored.id == artwork?.vndbID
        else { return }
        details = stored
    }

    fileprivate func saveDetails() throws {
        guard let details else {
            if FileManager.default.fileExists(atPath: detailsURL.path) { try FileManager.default.removeItem(at: detailsURL) }
            return
        }
        try JSONEncoder().encode(details).write(to: detailsURL, options: .atomic)
    }

    fileprivate func saveMetadata() throws {
        let metadata = Metadata(sizeBytes: sizeBytes, lastPlayed: lastPlayed,
                                removedFromContinuePlaying: removedFromContinuePlaying, artwork: artwork)
        let data = try JSONEncoder().encode(metadata)
        guard data.count <= 4096 else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: folder.appending(path: "library.json"), options: .atomic)
    }
}

@MainActor @Observable
final class LocalGameLibrary {
    static let shared = LocalGameLibrary()
    private nonisolated static var gamesDirectory: URL { URL.shioriDocuments.appending(path: "Local Games", directoryHint: .isDirectory) }

    private let root: URL
    private var importing: UUID?
    private var cancelImporting: (() -> Void)?
    private(set) var games: [LocalGame]
    private(set) var progress: Double?
    /// The game `progress` is putting files back into, nil for a new import.
    private(set) var restoring: UUID?

    init(root: URL = LocalGameLibrary.gamesDirectory) {
        self.root = root
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        var seen = Set<UUID>()
        games = names.compactMap { item in
            let folder = root.appending(path: item, directoryHint: .isDirectory)
            let title = folder.appending(path: "title.txt")
            guard let id = Self.identifier(folder),
                  (try? folder.resourceValues(forKeys: [.fileResourceTypeKey]).fileResourceType) == .directory,
                  let info = try? title.resourceValues(forKeys: [.fileResourceTypeKey, .fileSizeKey, .creationDateKey]),
                  info.fileResourceType == .regular, (info.fileSize ?? 0) <= 4096,
                  let name = try? String(contentsOf: title, encoding: .utf8), seen.insert(id).inserted
            else { return nil }
            var game = LocalGame(id: id, importName: name, folder: folder, installedAt: info.creationDate ?? .distantPast)
            game.loadMetadata()
            game.checkFiles()
            return game
        }.sorted(by: LocalGame.byName)
    }

    private nonisolated static func identifier(_ folder: URL) -> UUID? {
        let name = folder.lastPathComponent
        guard name.hasPrefix("local-") else { return nil }
        return UUID(uuidString: String(name.dropFirst(6)))
    }

    @discardableResult
    func importGame(from source: URL) async throws -> LocalGame {
        let game = try await copying { [root] id, progress in
            try LocalImport.install(source: source, id: id, root: root, progress: progress)
        }
        games.append(game)
        games.sort(by: LocalGame.byName)
        return game
    }

    /// Put back the files of a game that lost them. Its saves, history, title and cover stay.
    func restoreFiles(of id: UUID, from source: URL) async throws {
        guard let game = games.first(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
        guard importing == nil else { throw LocalImportError.busy }
        restoring = id
        defer { restoring = nil }
        let size = try await copying { importID, progress in
            try LocalImport.restore(source: source, id: importID, into: game, progress: progress)
        }
        update(id) { game in
            game.sizeBytes = size
            game.checkFiles()
        }
    }

    func cancelImport() { cancelImporting?() }

    /// Files can go or come back while Shiori is in the background (the Files app, a Mac).
    /// Files put back that way also need keeping out of backups.
    func refreshFiles() {
        for index in games.indices where games[index].id != restoring {
            var game = games[index]
            game.checkFiles()
            if !game.filesMissing { try? LocalImport.excludeFromBackup(game.base) }
            if game != games[index] { games[index] = game }
        }
    }

    /// One copy at a time, off the main thread, with its progress and cancellation.
    private func copying<T: Sendable>(_ work: @escaping @Sendable (UUID, @escaping ZipExtractor.Progress) throws -> T) async throws -> T {
        try Task.checkCancellation()
        guard importing == nil else { throw LocalImportError.busy }
        let id = UUID()
        importing = id
        progress = 0
        defer { importing = nil; progress = nil; cancelImporting = nil }
        let task = Task.detached(priority: .userInitiated) {
            var shown = 0.0
            return try work(id) { written, total, _ in
                guard total > 0 else { return }
                let fraction = Double(written) / Double(total)
                guard fraction - shown >= 0.005 else { return }
                shown = fraction
                Task { @MainActor in
                    if self.importing == id { self.progress = fraction }
                }
            }
        }
        cancelImporting = { task.cancel() }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func recordLaunch(_ id: UUID) {
        update(id) { game in
            game.lastPlayed = .now
            game.removedFromContinuePlaying = false
        }
    }

    func removeFromContinuePlaying(_ id: UUID) {
        update(id) { $0.removedFromContinuePlaying = true }
    }

    /// Older imports have only title.txt. Fill in the missing details without reimporting.
    func backfill(_ id: UUID, size: UInt64?, latestSave: Date?) {
        update(id) { game in
            if game.sizeBytes == nil { game.sizeBytes = size }
            if game.lastPlayed == nil { game.lastPlayed = latestSave }
        }
    }

    private func update(_ id: UUID, change: (inout LocalGame) -> Void) {
        guard let index = games.firstIndex(where: { $0.id == id }) else { return }
        change(&games[index])
        try? games[index].saveMetadata()
    }

    /// Write the new file before changing the selection. If either write fails the
    /// previous cover stays in use. Re-read the live entry after the network request.
    func setCover(_ jpeg: Data, vndbID: String, title: String, details: VNDBArtwork.Details? = nil, for id: UUID) throws {
        guard VNDBArtwork.validID(vndbID), (1...8_388_608).contains(jpeg.count) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let artwork = LocalGame.Artwork(id: UUID(), vndbID: vndbID, title: title)
        try changeCover(for: id, to: artwork, jpeg: jpeg, details: details)
    }

    func removeCover(for id: UUID) throws {
        try changeCover(for: id, to: nil, jpeg: nil, details: nil)
    }

    /// Fill in the details of the game's current match. Ignored if the match changed meanwhile.
    func setDetails(_ details: VNDBArtwork.Details, for id: UUID) throws {
        guard let index = games.firstIndex(where: { $0.id == id }), games[index].artwork?.vndbID == details.id else { return }
        var updated = games[index]
        updated.details = details
        try updated.saveDetails()
        games[index] = updated
    }

    /// Start the game afresh. Its saves, settings and read text move to `erased-saves` in its
    /// folder, where Files can reach them; deleting the game deletes those too. `saves` itself
    /// stays, as the engine links to it.
    func eraseSaves(of id: UUID, now: Date = .now) throws {
        guard let game = games.first(where: { $0.id == id }) else { return }
        let fm = FileManager.default
        let saves = game.folder.appending(path: "saves", directoryHint: .isDirectory)
        guard fm.fileExists(atPath: saves.path) else { return }
        let items = try fm.contentsOfDirectory(at: saves, includingPropertiesForKeys: nil)
        guard !items.isEmpty else { return }
        let stamp = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "-")
        var erased = game.folder.appending(path: "erased-saves/\(stamp)", directoryHint: .isDirectory)
        if fm.fileExists(atPath: erased.path) { erased = erased.deletingLastPathComponent().appending(path: "\(stamp)-\(UUID())") }
        try fm.createDirectory(at: erased, withIntermediateDirectories: true)
        for item in items { try fm.moveItem(at: item, to: erased.appending(path: item.lastPathComponent)) }
    }

    private func changeCover(for id: UUID, to artwork: LocalGame.Artwork?, jpeg: Data?, details: VNDBArtwork.Details?) throws {
        guard let index = games.firstIndex(where: { $0.id == id }) else { throw CocoaError(.fileNoSuchFile) }
        var updated = games[index]
        let previous = updated.coverURL
        updated.artwork = artwork
        if let jpeg, let url = updated.coverURL { try jpeg.write(to: url, options: .atomic) }
        do {
            try updated.saveMetadata()
        } catch {
            if let url = updated.coverURL { try? FileManager.default.removeItem(at: url) }
            throw error
        }
        // The match is saved. Without its details the page offers to get them again.
        updated.details = details?.id == artwork?.vndbID ? details : nil
        do { try updated.saveDetails() } catch { updated.details = nil }
        games[index] = updated
        games.sort(by: LocalGame.byName)
        if let previous { try? FileManager.default.removeItem(at: previous) }
    }

    func remove(_ game: LocalGame) throws {
        guard let index = games.firstIndex(where: { $0.id == game.id }) else { return }
        try FileManager.default.removeItem(at: games[index].folder)
        games.remove(at: index)
    }
}

private enum LocalImportError: LocalizedError {
    case busy, layout, unsupportedFile, tooLarge, diskSpace

    var errorDescription: String? {
        switch self {
        case .busy: "Another game is being imported."
        case .layout: "Choose one KiriKiri game folder containing data.xp3, or a ZIP of that folder."
        case .unsupportedFile: "Game files must be ordinary files and folders with unique names. Links aren’t supported."
        case .tooLarge: "This game exceeds the import limit of 64 GiB or 100,000 files."
        case .diskSpace: "There isn’t enough free space to import this game."
        }
    }
}

private enum LocalImport {
    /// A checked copy of a game, waiting in the temporary folder.
    private struct Staged {
        let folder: URL
        let base: URL
        let name: String
        let sizeBytes: UInt64
    }

    /// Only a finished game, with its own saves folder, moves into the library.
    static func install(source: URL, id: UUID, root: URL, progress: @escaping ZipExtractor.Progress) throws -> LocalGame {
        try staging(source, id: id, progress: progress) { staged in
            let fm = FileManager.default
            let ready = staged.folder
            try fm.createDirectory(at: ready.appending(path: "saves", directoryHint: .isDirectory), withIntermediateDirectories: true)
            let title = ready.appending(path: "title.txt")
            try staged.name.write(to: title, atomically: true, encoding: .utf8)
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            let folder = root.appending(path: "local-\(id.uuidString)", directoryHint: .isDirectory)
            try Task.checkCancellation()
            let installedAt = (try? title.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            try fm.moveItem(at: ready, to: folder)
            let imported = LocalGame(id: id, importName: staged.name, folder: folder, installedAt: installedAt,
                                     sizeBytes: staged.sizeBytes)
            try? imported.saveMetadata()
            return imported
        }
    }

    /// Moves the finished copy in as the game's `base`, replacing what's left of the old one.
    /// Returns its size.
    static func restore(source: URL, id: UUID, into game: LocalGame, progress: @escaping ZipExtractor.Progress) throws -> UInt64 {
        try staging(source, id: id, progress: progress) { staged in
            let fm = FileManager.default
            let old = staged.folder.appending(path: "old", directoryHint: .isDirectory)
            try Task.checkCancellation()
            let replaces = fm.fileExists(atPath: game.base.path)
            if replaces { try fm.moveItem(at: game.base, to: old) }
            do {
                try fm.moveItem(at: staged.base, to: game.base)
            } catch {
                if replaces { try? fm.moveItem(at: old, to: game.base) }
                throw error
            }
            return staged.sizeBytes
        }
    }

    /// The game can always be imported again; keep gigabytes out of iCloud device backups.
    static func excludeFromBackup(_ base: URL) throws {
        var base = base
        guard try base.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup != true else { return }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try base.setResourceValues(values)
    }

    /// Read the Files provider's coordinated URL while its security scope is active. The copy is
    /// checked before `finish` moves it, and whatever is left of it is deleted afterwards.
    private static func staging<T>(_ source: URL, id: UUID, progress: @escaping ZipExtractor.Progress,
                                   finish: (Staged) throws -> T) throws -> T {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appending(path: "import-\(id)", directoryHint: .isDirectory)
        let contents = staging.appending(path: "contents", directoryHint: .isDirectory)
        try fm.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        var error: NSError?
        var copied: Result<String, Error>?
        var sizeBytes: UInt64 = 0
        let report: ZipExtractor.Progress = { written, total, file in
            sizeBytes = written
            progress(written, total, file)
        }
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &error) { url in
            copied = Result {
                try Task.checkCancellation()
                switch try url.resourceValues(forKeys: [.fileResourceTypeKey]).fileResourceType {
                case .directory:
                    try copyFolder(url, into: contents, progress: report)
                    return source.lastPathComponent
                case .regular where url.pathExtension.lowercased() == "zip":
                    try ZipExtractor.extract(url, to: contents, checkGameSize: { try checkSize($0, at: contents) }, progress: report)
                    return source.deletingPathExtension().lastPathComponent
                default:
                    throw LocalImportError.layout
                }
            }
        }
        if let error { throw error }
        guard let copied else { throw LocalImportError.layout }
        let sourceName = try copied.get()
        try Task.checkCancellation()

        let game = try gameRoot(in: contents)
        let name = game == contents ? sourceName : game.lastPathComponent
        let ready = staging.appending(path: "game", directoryHint: .isDirectory)
        try fm.createDirectory(at: ready, withIntermediateDirectories: true)
        let base = ready.appending(path: "base", directoryHint: .isDirectory)
        try fm.moveItem(at: game, to: base)
        try excludeFromBackup(base)
        return try finish(Staged(folder: ready, base: base, name: name, sizeBytes: sizeBytes))
    }

    /// Unwrap at most one folder. A loose patch.xp3 alone is not a game.
    private static func gameRoot(in contents: URL) throws -> URL {
        var root = contents
        let entries = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                                 options: .skipsHiddenFiles)
        if entries.count == 1, let wrapper = entries.first, try wrapper.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
            root = wrapper
        }
        guard EngineDetection.detect(gameRoot: root)?.engine == "kirikiri",
              let data = try? FileHandle(forReadingFrom: root.appending(path: "data.xp3"))
        else { throw LocalImportError.layout }
        defer { try? data.close() }
        guard let header = try data.read(upToCount: 19), header.count == 19,
              header.starts(with: [0x58, 0x50, 0x33, 13, 10, 32, 10, 26, 0x8b, 0x67, 1])
        else { throw LocalImportError.layout }
        return root
    }

    private static func checkSize(_ bytes: UInt64, at destination: URL) throws {
        guard bytes <= 64 << 30 else { throw LocalImportError.tooLarge }
        let resources = try destination.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let free = resources.volumeAvailableCapacityForImportantUsage, Int64(bytes) > free {
            throw LocalImportError.diskSpace
        }
    }

    /// Preflight directory imports too. Stream each file so a multi-gigabyte archive
    /// can be cancelled without waiting for the entire copy.
    private static func copyFolder(_ source: URL, into destination: URL, progress: ZipExtractor.Progress) throws {
        let fm = FileManager.default
        var files: [(from: URL, to: URL, size: UInt64)] = []
        var total: UInt64 = 0
        var seen = Set<String>()
        var failure: Error?
        let keys: Set<URLResourceKey> = [.fileResourceTypeKey, .fileSizeKey]
        guard let items = fm.enumerator(at: source, includingPropertiesForKeys: Array(keys), errorHandler: { _, error in
            failure = error
            return false
        }) else { throw LocalImportError.unsupportedFile }
        for case let file as URL in items {
            try Task.checkCancellation()
            // Use nesting depth because the provider may resolve parent directory aliases.
            let path = file.pathComponents.suffix(items.level).joined(separator: "/")
            guard !path.isEmpty, !path.split(separator: "/").contains(".."), seen.insert(path.lowercased()).inserted else {
                throw LocalImportError.unsupportedFile
            }
            guard seen.count <= 100_000 else { throw LocalImportError.tooLarge }
            let values = try file.resourceValues(forKeys: keys)
            let target = destination.appending(path: path)
            switch values.fileResourceType {
            case .directory:
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
            case .regular:
                guard let size = values.fileSize, size >= 0 else { throw LocalImportError.unsupportedFile }
                total += UInt64(size)
                guard total <= 64 << 30 else { throw LocalImportError.tooLarge }
                files.append((file, target, UInt64(size)))
            default:
                throw LocalImportError.unsupportedFile
            }
        }
        if let failure { throw failure }
        try checkSize(total, at: destination)
        var written: UInt64 = 0
        for file in files {
            try Task.checkCancellation()
            guard fm.createFile(atPath: file.to.path, contents: nil) else { throw LocalImportError.unsupportedFile }
            let input = try FileHandle(forReadingFrom: file.from)
            defer { try? input.close() }
            let output = try FileHandle(forWritingTo: file.to)
            defer { try? output.close() }
            var remaining = file.size
            while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty {
                try Task.checkCancellation()
                guard chunk.count <= remaining else { throw LocalImportError.unsupportedFile }
                try output.write(contentsOf: chunk)
                remaining -= UInt64(chunk.count)
                written += UInt64(chunk.count)
                progress(written, total, file.from.lastPathComponent)
            }
            guard remaining == 0 else { throw LocalImportError.unsupportedFile }
        }
    }
}
#endif
