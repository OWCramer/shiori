// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// A capsule with the game's name and state under it, opening its page.
struct LibraryCell: View {
    let game: LibraryTitle
    @Environment(GameLibrary.self) private var games
    @Environment(EngineScanStore.self) private var engineScans

    var body: some View {
        let _ = RenderProbe.hit("LibraryCell")
        switch game {
        case let .steam(game):
            cell
                .modifier(GameDragSource(appID: game.appID))
                .modifier(PatchDropTarget(game: game))
        case .local:
            cell
        }
    }

    private var cell: some View {
        GameLink(game: game) {
            VStack(alignment: .leading, spacing: 6) {
                cover
                Text(game.name)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .contextMenu { LibraryGameMenuItems(game: game) }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var cover: some View {
        switch game {
        case let .steam(game):
            ShowcaseCapsule(game: game, status: games.status(for: game.appID))
        case let .local(game):
            Color.clear
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay { LocalGameArt(game: game) }
                .overlay(alignment: .bottom) {
                    LocalGameTitle(game: game, font: .headline)
                        .padding(10)
                        .padding(.bottom, 8)
                        .accessibilityHidden(true)
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "folder.fill")
                        .foregroundStyle(.white)
                        .font(.caption)
                        .padding(7)
                        .background(.black.opacity(0.4), in: .circle)
                        .padding(6)
                        .accessibilityHidden(true)
                }
                .clipShape(.rect(cornerRadius: ShowcaseMetrics.capsuleRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: ShowcaseMetrics.capsuleRadius)
                        .strokeBorder(.white.opacity(0.10), lineWidth: 0.5)
                }
        }
    }

    private var statusLine: String {
        switch game {
        case let .steam(game):
            libraryStatusLine(for: game, status: games.status(for: game.appID), games: games, history: .shared, engineScans: engineScans)
        case let .local(local):
            if let played = local.lastPlayed {
                "Local · \(played.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))"
            } else {
                "Local · \(EngineDetection.displayName(for: local.engine))"
            }
        }
    }
}
#endif
