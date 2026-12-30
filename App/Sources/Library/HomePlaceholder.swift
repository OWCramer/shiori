// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// What Home says with nothing to show.
struct HomePlaceholder: View {
    @Environment(SteamModel.self) private var steam

    var body: some View {
        if !steam.hasAccount {
            EmptyLocalLibrary()
        } else if steam.isLoadingLibrary, steam.library.isEmpty {
            VStack(spacing: 12) {
                ProgressView()
                Text("Loading library…").foregroundStyle(.secondary).fixedSize()
            }
        } else if let error = steam.libraryError {
            ContentUnavailableView("Couldn't Load Library", systemImage: "exclamationmark.triangle",
                                   description: Text(error))
        } else if !steam.library.isEmpty {
            ContentUnavailableView("No Visual Novels", systemImage: "books.vertical",
                                   description: Text("Tap + to add games."))
        } else {
            ContentUnavailableView("No Games", systemImage: "books.vertical",
                                   description: steam.offlineReason.map { Text($0) })
        }
    }
}

/// The first import is available from every empty library tab.
struct EmptyLocalLibrary: View {
    @Environment(ShellModel.self) private var shell

    var body: some View {
        VStack(spacing: 22) {
            Image(.hanafudaCard)
                .resizable()
                .scaledToFit()
                .frame(width: 112)
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Add Your First Game").font(.title2.bold())
                Text("Choose a game folder or ZIP file from Files.")
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            Button("Import Game", systemImage: "folder.badge.plus", action: shell.addGame)
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .tint(Color(red: 0.80, green: 0.18, blue: 0.22))
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: 360)
    }
}
#endif
