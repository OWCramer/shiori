// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

import Foundation

/// How a library list is ordered.
enum LibrarySort: String, CaseIterable, Identifiable {
    case name = "Name"
    case recent = "Recently Played"
    case size = "Size"
    var id: Self { self }

    #if os(iOS)
    /// The games in this order. `lastActivity` and `size` look a game up.
    func sorted(_ games: [LibraryTitle], lastActivity: (LibraryTitle) -> Date?, size: (LibraryTitle) -> UInt64) -> [LibraryTitle] {
        switch self {
        case .name:
            return games
        case .recent:
            // Games never played keep their (name) order, after the played ones.
            return games.enumerated().sorted { a, b in
                switch (lastActivity(a.element), lastActivity(b.element)) {
                case let (x?, y?): x > y
                case (.some, nil): true
                case (nil, .some): false
                case (nil, nil): a.offset < b.offset
                }
            }.map(\.element)
        case .size:
            return games.sorted { size($0) > size($1) }
        }
    }
    #endif
}
