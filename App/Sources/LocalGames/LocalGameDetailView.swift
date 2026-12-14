// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// A title-coloured cover with Shiori's gold rings. No artwork lookup for private imports.
struct LocalGameArt: View {
    let game: LocalGame

    var body: some View {
        ArtworkPlaceholder(title: game.name)
            .overlay {
                Canvas { context, size in
                    let gold = Color(red: 0.98, green: 0.85, blue: 0.66)
                    let unit = min(size.width, size.height)
                    let sun = CGPoint(x: size.width / 2, y: size.height * 0.32)
                    func circle(_ centre: CGPoint, _ radius: CGFloat) -> Path {
                        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius))
                    }
                    context.fill(circle(sun, unit * 0.066), with: .color(gold.opacity(0.95)))
                    for scale in [0.095, 0.108] {
                        context.stroke(circle(sun, unit * scale), with: .color(gold.opacity(0.55)), lineWidth: 0.8)
                    }
                    for corner in [CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height)] {
                        for ring in 0..<5 {
                            let radius = unit * (0.28 + CGFloat(ring) * 0.07)
                            context.stroke(circle(corner, radius), with: .color(gold.opacity(0.22)), lineWidth: 1)
                        }
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

struct LocalGameTitle: View {
    let game: LocalGame
    var font: Font = .largeTitle
    var alignment: TextAlignment = .center

    var body: some View {
        Text(game.name)
            .font(font)
            .fontDesign(.serif)
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .multilineTextAlignment(alignment)
            .lineLimit(3)
            .minimumScaleFactor(0.6)
            .shadow(color: .black.opacity(0.6), radius: 8, y: 2)
    }
}

/// A local game's page follows its library entry, even if another tab removes it.
struct LocalGameDetailView: View {
    let game: LocalGame
    @Environment(GameLibrary.self) private var games
    @Environment(\.dismiss) private var dismiss
    @State private var overscroll: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    @State private var confirmingDelete = false
    @State private var deleteError: String?

    private var current: LocalGame? { LocalGameLibrary.shared.games.first { $0.id == game.id } }

    var body: some View {
        Group {
            if let current {
                page(current)
            } else {
                ContentUnavailableView("Game Removed", systemImage: "folder.badge.minus",
                                       description: Text("This game is no longer on this device."))
            }
        }
        .background { Color.black.ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Delete Game and Saves?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive, action: remove)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes Shiori’s copy of \(game.name) and all its local saves.")
        }
        .alert("Couldn’t Delete Game", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
    }

    private func page(_ game: LocalGame) -> some View {
        let height = GameHeroHeader.height(forViewport: viewportHeight)
        return ScrollView {
            VStack(spacing: 0) {
                StretchyHeader(height: height, overscroll: overscroll) {
                    LocalGameArt(game: game)
                        .mask { LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom) }
                }
                .ignoresSafeArea(.container, edges: .horizontal)
                .overlay(alignment: .bottom) {
                    LocalGameTitle(game: game)
                        .frame(maxWidth: GamePageMetrics.readableWidth, maxHeight: height * 0.47, alignment: .bottom)
                        .padding(GamePageMetrics.margin)
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(spacing: 14) {
                    Text("Local Game · \(EngineDetection.displayName(for: game.engine))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button { games.playLocal(game) } label: {
                        GameActionLabel(title: "Play", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .tint(.green)
                    .disabled(!games.canPlayLocal(game))
                    Text("To leave the game, hold two fingers on the screen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    details(game)
                        .padding(.top, 14)
                }
                .frame(maxWidth: GamePageMetrics.readableWidth)
                .padding(.horizontal, GamePageMetrics.margin)
            }
            .padding(.bottom, 40)
        }
        .scrollOverscroll($overscroll)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
        .ignoresSafeArea(edges: .top)
    }

    private func details(_ game: LocalGame) -> some View {
        GamePageSection(title: "On This Device", footer: "Saves stay on this device. Shiori doesn’t sync them to Steam or iCloud.") {
            if let played = game.lastPlayed {
                GamePageValueRow(title: "Last played", value: played.formatted(.relative(presentation: .named)))
            }
            GamePageValueRow(title: "Imported", value: game.installedAt.formatted(date: .abbreviated, time: .omitted))
            if let size = game.sizeBytes {
                GamePageValueRow(title: "Game files", value: size.formatted(.byteCount(style: .file)))
            }
            GamePageRow {
                Button("Open in Files", systemImage: "folder") { openInFiles(game.folder) }
            }
            GamePageRow {
                Button("Delete Game and Saves", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                    .disabled(games.kirikiriSession?.folder == game.folder)
            }
        }
    }

    private func remove() {
        guard let current, games.kirikiriSession?.folder != current.folder else { return }
        do {
            try LocalGameLibrary.shared.remove(current)
            dismiss()
        } catch {
            deleteError = error.localizedDescription
        }
    }
}
#endif
