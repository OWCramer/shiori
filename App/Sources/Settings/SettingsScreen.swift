// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// Settings on iPhone and iPad (design A): the Steam account, storage with a bar of what
/// each game takes, saves, engines, Denpasoft, SteamGridDB, and about.
struct SettingsScreen: View {
    /// In the iPad's sidebar rather than a sheet: no Done button.
    var isTab = false
    @Environment(SteamModel.self) private var steam
    @Environment(\.dismiss) private var dismiss
    @State private var connectingSteam = false
    @State private var signingInToDenpasoft = false
    @State private var uploads = SteamCloudSync.uploadsEnabled
    @State private var metalFX = ShioriKrkrGameViewController.upscalingEnabled

    var body: some View {
        NavigationStack {
            Form {
                if steam.hasAccount {
                    SettingsAccountSection()
                } else {
                    Section {
                        Button("Connect Steam", systemImage: "gamecontroller") { connectingSteam = true }
                    } header: {
                        Text("Account")
                    } footer: {
                        if let reason = steam.resumeError { Text(reason) }
                        Text("Add your Steam library alongside your local games. Local saves stay on this device.")
                    }
                }
                SettingsStorageSection()
                if steam.hasAccount {
                    Section {
                        NavigationLink {
                            CollectionsScreen()
                        } label: {
                            Label("Collections", systemImage: "square.stack")
                        }
                    }
                    Section {
                        Toggle(isOn: $uploads) {
                            Label("Upload Saves to Steam Cloud", systemImage: "icloud.and.arrow.up")
                        }
                    } header: {
                        Text("Saves")
                    } footer: {
                        Text("Saves upload when a game closes and replace older copies in Steam Cloud, which Shiori backs up first.")
                    }
                }
                Section {
                    Toggle(isOn: $metalFX) {
                        Label("MetalFX Upscaling", systemImage: "sparkles.tv")
                    }
                    LabeledContent("Ren'Py Versions", value: RenPyEngine.runtimeVersion)
                } header: {
                    Text("Engines")
                } footer: {
                    Text("Sharpens KiriKiri games drawn at 720p. Applies the next time a game starts.")
                }
                Section {
                    if steam.hasAccount {
                        Toggle(isOn: Binding(get: { PlayerReports.shared.isSharing }, set: { PlayerReports.shared.isSharing = $0 })) {
                            Label("Share Compatibility Data", systemImage: "chart.bar")
                        }
                    }
                } footer: {
                    if steam.hasAccount {
                        Text("Sends each Steam game's play time, unexpected exits and your rating to the compatibility list, with your device model and iOS version. Nothing about your Steam account or saves.")
                    }
                }
                // Denpasoft sells and gives away 18+ patches: shown only when the account allows adult content.
                if steam.hasAccount {
                    if steam.allowsAdultContent { DenpasoftSection(signingIn: $signingInToDenpasoft) }
                    SteamGridDBKeySection()
                }
                SettingsAboutSection()
            }
            .navigationTitle("Settings")
            .toolbar {
                if !isTab {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: close)
                    }
                }
            }
            // On the Form, not its row: a sheet attached to a Form row is dismissed as it appears.
            // Checked again when it closes, as well as live while it's open.
            .sheet(isPresented: $connectingSteam) { SteamSignInSheet() }
            .sheet(isPresented: $signingInToDenpasoft, onDismiss: checkDenpasoft) {
                DenpasoftWebSheet(url: DenpasoftAccount.account, title: "Sign In to Denpasoft")
            }
            .onChange(of: uploads) { _, on in SteamCloudSync.uploadsEnabled = on }
            .onChange(of: metalFX) { _, on in ShioriKrkrGameViewController.upscalingEnabled = on }
        }
    }

    private func close() { dismiss() }

    private func checkDenpasoft() {
        Task { await DenpasoftAccount.shared.checkSession() }
    }
}
#endif
