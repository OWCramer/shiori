// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// One arrangement of Home's action row. `labels`: how many of Play and Details keep
/// their words (2, 1 or 0).
struct HomeActionButtons: View {
    let game: LibraryTitle
    @Environment(GameLibrary.self) private var games
    var showsSync: Bool
    var labels: Int

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                switch game {
                case let .steam(game):
                    PrimaryGameButton(game: game, compact: labels < 1)
                case let .local(game):
                    Button { games.playLocal(game) } label: {
                        GameActionLabel(title: "Play", systemImage: "play.fill", iconOnly: labels < 1)
                            .padding(.horizontal, labels < 1 ? 0 : 8)
                    }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(labels < 1 ? .circle : .capsule)
                    .tint(.green)
                    .disabled(!games.canPlayLocal(game))
                }
                GameLink(game: game) {
                    GameActionLabel(title: "Details", systemImage: "info.circle", iconOnly: labels < 2)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(labels < 2 ? .circle : .capsule)
                if showsSync, let appID = game.steamID { SyncSavesButton(appID: appID) }
                Menu {
                    LibraryGameMenuItems(game: game)
                } label: {
                    GameActionLabel(title: "More", systemImage: "ellipsis", iconOnly: true)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
            .fixedSize()
        }
    }
}
#endif
