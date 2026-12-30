// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UIKit

/// Files and storage: how much room the game takes, where its folder is, opening it in
/// Files, Artemis's archive browser, verifying against Steam, and deleting it.
struct FilesSection: View {
    let game: LibraryGame
    let record: GameRecord
    let model: GamePageModel
    @Environment(GameLibrary.self) private var games

    private var appID: UInt32 { game.appID }
    private var folder: URL { games.folder(appID: appID, name: game.name) }

    var body: some View {
        GamePageSection(title: "Files & Storage",
                        footer: "base holds Steam's files; patch holds your changes.") {
            GamePageValueRow(title: "On this \(UIDevice.current.localizedModel)",
                             value: record.sizeBytes.formatted(.byteCount(style: .file)))
            GamePageValueRow(title: "Downloaded", value: record.installedAt.formatted(date: .abbreviated, time: .omitted),
                             detail: record.branch.map { "Steam version: \(GameText.branch($0, of: game))" })
            GameFolderRow(folder: folder)
            if record.engine?.engine == "artemis" {
                GamePageRow {
                    Button("Browse Archives", systemImage: "archivebox", action: browseArchives)
                }
            }
            GamePageRow {
                Button("Verify Files", systemImage: "checkmark.shield", action: verify)
                    .disabled(isVerifying)
            }
            if let report = games.verifyReports[appID] {
                GamePageRow {
                    VerifyReportView(report: report, patchCount: model.patchFiles.count)
                }
            }
            GamePageRow {
                Button("Delete Download", systemImage: "trash", role: .destructive, action: delete)
            }
        }
    }

    private var isVerifying: Bool {
        if case .verifying = games.status(for: appID) { true } else { false }
    }

    private func browseArchives() { model.browsingArchives = true }
    private func verify() { games.verify(appID: appID) }
    private func delete() { model.confirmingDelete = true }
}

/// A successful handoff can still leave Files at its last location on a cold start.
struct GameFolderRow: View {
    let folder: URL
    @Environment(GameLibrary.self) private var games

    static func path(_ folder: URL) -> String {
        let parent = folder.deletingLastPathComponent().lastPathComponent
        return "On My \(UIDevice.current.localizedModel) › Shiori › \(parent) › \(folder.lastPathComponent)"
    }

    var body: some View {
        GamePageRow {
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    games.openInFiles(folder)
                } label: {
                    Label("Open in Files", systemImage: "folder")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                Text("If Files opens elsewhere, tap again.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(Self.path(folder))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }
}
#endif
