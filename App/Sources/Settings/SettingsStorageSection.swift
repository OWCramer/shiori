// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UIKit

/// What downloaded games take: the total, what's free, a bar with a segment per game, and
/// each game's size, largest first.
struct SettingsStorageSection: View {
    @Environment(GameLibrary.self) private var games
    @Environment(SteamModel.self) private var steam

    /// How many games get a colour of their own in the bar; the rest share one.
    static let coloured = 6

    private struct Item: Identifiable {
        let id: String
        let name: String
        let sizeBytes: UInt64
    }

    private var installed: [Item] {
        let downloads = games.installedRecords.values.map {
            Item(id: "game-\($0.appID)", name: $0.name, sizeBytes: $0.sizeBytes)
        }
        let local = LocalGameLibrary.shared.games.filter { !$0.filesMissing }.map {
            Item(id: "local-\($0.id)", name: "\($0.name) · Local", sizeBytes: $0.sizeBytes ?? 0)
        }
        if !steam.hasAccount, !downloads.isEmpty {
            let total = downloads.reduce(UInt64(0)) { $0 + $1.sizeBytes }
            return (local + [Item(id: "downloads", name: "Steam Downloads", sizeBytes: total)])
                .sorted { $0.sizeBytes > $1.sizeBytes }
        }
        return (downloads + local).sorted { $0.sizeBytes > $1.sizeBytes }
    }

    private var freeSpace: Int64? {
        (try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
    }

    var body: some View {
        let installed = installed
        let gameCount = games.installedRecords.count + LocalGameLibrary.shared.games.count { !$0.filesMissing }
        let total = installed.reduce(0) { $0 + $1.sizeBytes }
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(total.formatted(.byteCount(style: .file)))
                        .font(.title)
                        .bold()
                    Text("in \(gameCount) game\(gameCount == 1 ? "" : "s")")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let freeSpace {
                        Text("\(freeSpace.formatted(.byteCount(style: .file))) free")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                if total > 0 {
                    StorageBar(sizes: installed.map(\.sizeBytes), free: freeSpace.map { UInt64(max(0, $0)) })
                }
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            ForEach(Array(installed.prefix(Self.coloured).enumerated()), id: \.element.id) { index, record in
                StorageGameRow(name: record.name, sizeBytes: record.sizeBytes, colour: StorageBar.colour(index))
            }
            let rest = Array(installed.dropFirst(Self.coloured))
            if !rest.isEmpty {
                DisclosureGroup {
                    ForEach(rest) { record in
                        StorageGameRow(name: record.name, sizeBytes: record.sizeBytes, colour: .gray)
                    }
                } label: {
                    LabeledContent("\(rest.count) More Game\(rest.count == 1 ? "" : "s")",
                                   value: rest.reduce(0) { $0 + $1.sizeBytes }.formatted(.byteCount(style: .file)))
                }
            }
        } header: {
            Text("Storage on This \(UIDevice.current.localizedModel)")
        } footer: {
            Text("Games aren't included in iCloud backups.")
        }
    }
}
#endif
