// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SteamKit
import SwiftUI

/// Signing in to Steam on iPhone and iPad (design A): Shiori's Hanafuda card and what the
/// app does on the left (or above), and the step in progress on a plain card beside it
/// (or below). It opens on the QR code, for the Steam app on another device; Use Account
/// Name switches to the account form (with Steam Guard) for anyone with only this device.
/// The QR code comes first on every visit: the choice isn't remembered.
struct SignInScreen: View {
    @Environment(SteamModel.self) private var steam
    @State private var size: CGSize = .zero
    @State private var method: SignInMethod = SignInPreview.method ?? .qr

    /// Side by side when there's room (iPad, an iPhone on its side).
    private var twoColumns: Bool { size.width >= 700 }

    /// The step to show: Steam's, or one picked with `-ShioriSignInPreview` (Debug).
    private var step: SignInStep { SignInPreview.step ?? SignInStep(steam.signIn, method: method) }

    var body: some View {
        ScrollView {
            Group {
                if twoColumns {
                    HStack(alignment: .center, spacing: 48) {
                        SignInIntro(alignment: .leading, showsFeatures: true)
                            .frame(maxWidth: 380, alignment: .leading)
                        card
                            .frame(maxWidth: 440)
                    }
                    .frame(maxWidth: 900)
                } else {
                    VStack(spacing: 28) {
                        if size.height >= 760 {
                            SignInIntro(alignment: .center, showsFeatures: false)
                        }
                        card
                    }
                    .frame(maxWidth: 440)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity)
            // Centred when it fits; scrolls when it doesn't (large text, a phone on its side).
            .frame(minHeight: size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background { SignInBackdrop() }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .preferredColorScheme(.dark)
        .task {
            guard SignInPreview.step == nil, !steam.hasAccount else { return }
            await steam.adoptSyncedSession(requested: true)
            if !Task.isCancelled, method == .qr, case .idle = steam.signIn { startQR() }
        }
        .onChange(of: steam.signIn) { _, signIn in
            if method == .qr, case .idle = signIn { startQR() }
        }
    }

    private var card: some View {
        SignInStepCard(step: step, useAccountName: useAccountName, useQR: useQR)
    }

    private func useAccountName() {
        method = .accountName
        steam.cancelSignIn()
    }

    private func useQR() {
        method = .qr
        startQR()
    }

    /// Asks Steam for a QR code, unless a preview is showing or a sign-in is already saved.
    private func startQR() {
        guard SignInPreview.step == nil, !steam.isLoggedOn, !steam.hasStoredSession else { return }
        steam.startQRSignIn()
    }
}

/// The same connection flow is available before onboarding and inside Settings.
/// Closing it abandons just this attempt, including any pending Steam Guard prompt.
struct SteamSignInSheet: View {
    @Environment(SteamModel.self) private var steam
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SignInScreen()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
        }
        .preferredColorScheme(.dark)
        .onChange(of: steam.hasAccount, initial: true) { _, connected in
            if connected { dismiss() }
        }
        .onDisappear {
            if !steam.hasAccount { steam.cancelSignIn() }
        }
    }
}
#endif
