// This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
// If a copy of the MPL was not distributed with this file, You can obtain one at
// https://mozilla.org/MPL/2.0/.

import Foundation

/// Which release this is, and how it was installed. Every channel ships the same binary; the unsigned
/// IPA (AltStore, SideStore, other sideloading) only has `ShioriSideloaded` set in its
/// Info.plist, by Scripts/release/package-ipa.sh.
enum Distribution {
    /// The release's version. TestFlight builds keep one CFBundleShortVersionString, so Apple
    /// doesn't review each release in full, and carry the real one in `ShioriRelease`
    /// (Scripts/release/sign-for-testflight.sh).
    static let version = Bundle.main.object(forInfoDictionaryKey: "ShioriRelease") as? String
        ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"

    /// Signed with the player's own Apple account, which can't use Shiori's iCloud container
    /// or App Attest, and may change the bundle ID.
    static let isSideloaded: Bool = {
        #if DEBUG
        // `-ShioriSideloaded YES` tries the sideloaded behaviour without packaging an IPA.
        if UserDefaults.standard.bool(forKey: "ShioriSideloaded") { return true }
        #endif
        return Bundle.main.object(forInfoDictionaryKey: "ShioriSideloaded") as? Bool ?? false
    }()
}
