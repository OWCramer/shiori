// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

/// Both local and connected libraries use this import flow. Import never launches a game.
struct LocalGameImportSection: View {
    @Binding var errorMessage: String?
    let onImported: (LocalGame) -> Void
    private let library = LocalGameLibrary.shared
    @State private var picking = false
    @State private var type: UTType = .folder
    @State private var importing: Task<Void, Never>?

    var body: some View {
        Section {
            if let progress = library.progress {
                ProgressView(value: progress) { Text("Importing…") }
                if let importing {
                    Button("Cancel Import", role: .cancel) { importing.cancel() }
                }
            } else {
                Button("Choose Folder", systemImage: "folder") { pick(.folder) }
                Button("Choose ZIP File", systemImage: "doc.zipper") { pick(.zip) }
            }
        } header: {
            Text("Import from Files")
        } footer: {
            Text("Choose a game you own. Only play games from sources you trust. Their scripts can access Shiori’s files and saved credentials.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [type]) { result in
            switch result {
            case .success(let url): startImport(url)
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
    }

    private func pick(_ type: UTType) {
        self.type = type
        picking = true
    }

    private func startImport(_ url: URL) {
        importing = Task {
            defer { importing = nil }
            do {
                let game = try await library.importGame(from: url)
                onImported(game)
            } catch is CancellationError {}
            catch { if !Task.isCancelled { errorMessage = error.localizedDescription } }
        }
    }
}

extension View {
    /// Keep errors on the list even if a Steam search hides the import section.
    func localGameAlert(_ message: Binding<String?>) -> some View {
        alert("Local Games", isPresented: Binding(get: { message.wrappedValue != nil },
                                                 set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
#endif
