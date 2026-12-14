// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI

/// A page pushed in one of the library's navigation stacks: a game, or a collection.
enum LibraryRoute: Hashable {
    case game(LibraryTitle)
    /// A collection or sub-group, by id (`LibraryCollections`), opened on part of it or whole.
    case collection(String, scope: CollectionScope? = nil)
}

extension View {
    /// The pages the library's stacks push: games and collections.
    func libraryDestinations() -> some View {
        navigationDestination(for: LibraryRoute.self) { route in
            switch route {
            case let .game(game): ZoomedGamePage(game: game)
            case let .collection(id, scope): CollectionPage(collectionID: id, scope: scope)
            }
        }
    }
}
#endif
