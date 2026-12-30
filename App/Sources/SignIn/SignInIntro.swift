// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// Starting a local library never requests a Steam sign-in code.
struct WelcomeScreen: View {
    @Environment(SteamModel.self) private var steam
    @State private var connecting = false
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 38) {
                SignInIntro(alignment: .center, showsFeatures: false)
                VStack(spacing: 14) {
                    Button { connecting = true } label: {
                        Label("Connect Steam", systemImage: "gamecontroller")
                            .bold()
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Color(red: 0.80, green: 0.18, blue: 0.22))
                    Button(action: steam.continueWithoutSteam) {
                        Label("Continue Without Steam", systemImage: "folder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    Text("Import games from Files and connect Steam later in Settings.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                }
                .controlSize(.large)
            }
            .frame(maxWidth: 380)
            .padding(28)
            .frame(maxWidth: .infinity, minHeight: height)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .background { SignInBackdrop() }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $connecting) { SteamSignInSheet() }
    }
}

/// The Hanafuda card and Shiori's name, shared between welcome and Steam sign-in.
struct SignInIntro: View {
    let alignment: HorizontalAlignment
    var showsFeatures = true

    var body: some View {
        VStack(alignment: alignment, spacing: 18) {
            Image(.hanafudaCard)
                .resizable()
                .scaledToFit()
                .frame(width: 110)
                .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
                .accessibilityHidden(true)
            VStack(alignment: alignment, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Shiori").font(.largeTitle).bold()
                    Text("栞")
                        .font(.title)
                        .foregroundStyle(Color(red: 0.98, green: 0.75, blue: 0.82))
                        .accessibilityLabel("bookmark, in Japanese")
                }
                Text("Play the visual novels you own on your \(UIDevice.current.localizedModel).")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(alignment == .leading ? .leading : .center)
            }
            if showsFeatures {
            VStack(alignment: .leading, spacing: 12) {
                SignInFeature(systemImage: "arrow.down.circle", text: "Downloads your games straight from Steam.")
                SignInFeature(systemImage: "play.circle", text: "Plays them here: Ren'Py, KiriKiri, Artemis and more.")
                SignInFeature(systemImage: "icloud", text: SaveSync.supportsICloud
                    ? "Keeps your saves with Steam Cloud and iCloud."
                    : "Syncs saves with Steam Cloud for supported games.")
            }
            .frame(maxWidth: 380, alignment: .leading)
            }
        }
    }
}

/// One thing Shiori does.
private struct SignInFeature: View {
    let systemImage: String
    let text: String

    var body: some View {
        Label {
            Text(text).foregroundStyle(.primary)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(Color(red: 0.98, green: 0.75, blue: 0.82))
        }
        .font(.callout)
    }
}
#endif
