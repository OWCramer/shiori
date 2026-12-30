// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import Kingfisher
import SwiftUI

/// Shared by the library's capsules and the title and cover picker.
struct LocalGameCover: View {
    let game: LocalGame

    var body: some View {
        Color.clear
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay { LocalGameArt(game: game, layout: .cover) }
    }
}

/// The selected image lives in this import's folder. Keep only decoded copies in memory.
struct LocalGameArt: View {
    enum Layout { case cover, banner, card }

    let game: LocalGame
    var layout: Layout = .banner

    var body: some View {
        Color.clear
            .overlay {
                if let url = game.coverURL, url.isFileURL {
                    KFImage.dataProvider(LocalFileImageDataProvider(fileURL: url))
                        .cacheMemoryOnly()
                        .downsampling(size: CGSize(width: 420, height: 630))
                        .cancelOnDisappear(true)
                        .placeholder { fallback }
                        .onFailureView { fallback }
                        .contentConfigure { image in artwork(image.resizable()) }
                } else {
                    fallback
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    /// Keep the complete portrait visible, extending its colours to fill the frame.
    /// Banners and Continue Playing reserve the lower area for the game's title.
    private func artwork(_ image: Image) -> some View {
        Color.black
            .overlay {
                image.scaledToFill()
                    .blur(radius: 20, opaque: true)
                    .opacity(0.5)
            }
            .overlay {
                if layout == .cover {
                    image.scaledToFit()
                } else {
                    GeometryReader { proxy in
                        let height = proxy.size.height
                        image.scaledToFit()
                            .clipShape(.rect(cornerRadius: layout == .card ? 4 : 9))
                            .shadow(color: .black.opacity(0.45), radius: 9, y: 4)
                            .frame(maxWidth: .infinity)
                            .frame(height: height * (layout == .card ? 0.5 : 0.46))
                            .padding(.top, height * (layout == .card ? 0.06 : 0.18))
                    }
                }
            }
    }

    private var fallback: some View {
        GeneratedCover(game: game)
            .overlay(alignment: .bottom) {
                if layout == .cover {
                    // In small list thumbnails the title already sits beside the cover.
                    GeometryReader { proxy in
                        if proxy.size.width >= 72 {
                            LocalGameTitle(game: game, font: .headline)
                                .padding(10)
                                .padding(.bottom, 8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        }
                    }
                }
            }
    }
}

/// A title-coloured cover with Shiori's gold rings.
private struct GeneratedCover: View {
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
    @State private var saves = SaveInventory.empty
    @Environment(\.scenePhase) private var scenePhase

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
            Text("This removes Shiori’s copy of \(current?.name ?? game.name) and all its local saves.")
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
                    Text(byline(game))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if game.filesMissing {
                        LocalGameRestoreView(game: game)
                    } else {
                        actions(game)
                        Text(status(game))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    VStack(spacing: GamePageMetrics.sectionSpacing) {
                        LocalGameAboutSection(game: game)
                        LocalGameSavesSection(game: game, saves: saves) { Task { await readSaves(game) } }
                        LocalGameFilesSection(game: game) { confirmingDelete = true }
                    }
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
        // Again after playing, and after a visit to Files.
        .task(id: scenePhase == .active && games.kirikiriSession == nil) { await readSaves(game) }
    }

    private func byline(_ game: LocalGame) -> String {
        let parts = [game.details?.developers.prefix(2).formatted(), game.details?.year].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? "Local Game" : parts.joined(separator: " · ")
    }

    /// How to leave until the game has been played, then where the player left off.
    private func status(_ game: LocalGame) -> String {
        guard let played = game.lastPlayed else { return "To leave the game, hold two fingers on the screen." }
        let last = "Last played \(played.formatted(.relative(presentation: .named)))"
        return saves.slots == 0 ? last : "\(last) · \(saves.slots) \(saves.slots == 1 ? "save" : "saves")"
    }

    private func readSaves(_ game: LocalGame) async {
        let folder = game.folder, engine = game.engine
        saves = await Task.detached(priority: .userInitiated) { SaveInventory.read(gameFolder: folder, engine: engine) }.value
    }

    private func actions(_ game: LocalGame) -> some View {
        // A shared GlassEffectContainer can swallow taps on the menu row over Play.
        HStack(spacing: 12) {
            Button { games.playLocal(game) } label: {
                GameActionLabel(title: "Play", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(.green)
            .disabled(!games.canPlayLocal(game))
            Menu {
                LocalGameMenuItems(game: game)
            } label: {
                GameActionLabel(title: "More", systemImage: "ellipsis", iconOnly: true)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .controlSize(.large)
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
