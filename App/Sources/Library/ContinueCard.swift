// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// A game you've played: its landscape art with a scrim, its name and when you last
/// played in plain text, and one solid Play button. Content, so no Liquid Glass on it.
struct ContinueCard: View {
    let game: LibraryTitle
    @Environment(GameLibrary.self) private var games
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var canPlay: Bool {
        switch game {
        case let .steam(game): games.playBlocker(appID: game.appID) == nil
        case let .local(game): games.canPlayLocal(game)
        }
    }

    private var launching: Bool { game.steamID.flatMap { games.launchPhase(for: $0) } != nil }

    @ViewBuilder private var art: some View {
        switch game {
        case let .steam(game): LandscapeArt(game: game)
        case let .local(game):
            Color.clear.aspectRatio(460 / 215, contentMode: .fit)
                .overlay { LocalGameArt(game: game, layout: .card) }
        }
    }

    var body: some View {
        GameLink(game: game) {
            art
                .frame(width: sizeClass == .regular ? ShowcaseMetrics.wideCard : ShowcaseMetrics.card)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.name)
                            .font(.headline)
                            .lineLimit(1)
                        if let activity = game.lastActivity(.shared) {
                            Text(activity.description)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.8))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.leading, 14)
                    .padding(.trailing, canPlay ? 72 : 14)
                    .padding(.top, 36)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
                    }
                }
                .clipShape(.rect(cornerRadius: ShowcaseMetrics.cardRadius))
                .contentShape(.rect(cornerRadius: ShowcaseMetrics.cardRadius))
        }
        .buttonStyle(.plain)
        // Outside the link's label, so it takes its own taps.
        .overlay(alignment: .bottomTrailing) {
            if canPlay {
                Button(action: play) {
                    if launching {
                        ProgressView().tint(.white)
                    } else {
                        Label("Play \(game.name)", systemImage: "play.fill").labelStyle(.iconOnly)
                    }
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .tint(.green)
                .disabled(launching)
                .padding(12)
            }
        }
        .hoverEffect(.lift)
        .contextMenu { LibraryGameMenuItems(game: game) }
    }

    private func play() {
        switch game {
        case let .steam(game): games.play(appID: game.appID)
        case let .local(game): games.playLocal(game)
        }
    }
}
#endif
