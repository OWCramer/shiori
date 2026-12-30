# Shiori

A player for the visual novels you own, on iPhone, iPad and Apple TV. Connect Steam to download your PC games, or start with games from Files on iPhone and iPad. Play with touch, a keyboard and pointer, or a controller.

Shiori doesn't include or sell any games, and this repository holds no game content. Local imports currently support compatible KiriKiri games.

[Join the TestFlight beta](https://testflight.apple.com/join/p6CHjMne) · [Website](https://ocramer.com/apps/shiori) · [Support](https://ocramer.com/apps/shiori/support) · [Privacy Policy](https://ocramer.com/apps/shiori/privacy) · [Compatibility](https://compat.ocramer.com) · [Patches](https://github.com/OWCramer/shiori-patches)

## Installing

- **TestFlight:** [join the beta](https://testflight.apple.com/join/p6CHjMne).
- **AltStore or SideStore:** add the source `https://owcramer.github.io/shiori/altstore.json`.
- **IPA:** download the unsigned `Shiori.ipa` from the [latest release](https://github.com/OWCramer/shiori/releases/latest) and install it with the sideloading tool you use.

All three are the same build. AltStore and other sideloading sign it with your own Apple account, so there it can't sync saves through iCloud or send compatibility data. Steam Cloud works for the games that support it.

## Engines

Shiori runs each game on a native runtime for its engine. Each engine is its own repository and Swift package:

| Engine | Package | Runtime |
|---|---|---|
| Ren'Py 6.99–8 | in this repository (`App/RenPy`) | Ren'Py's own iOS runtime (renios), embedded CPython and SDL2 |
| KiriKiri / KiriKiri Z | [KiriKit](https://github.com/OWCramer/KiriKit) | krkr2's core with Shiori's environment and Metal compositor |
| Artemis | [ArtemisKit](https://github.com/OWCramer/ArtemisKit) | Shiori's own interpreter (Swift, Lua 5.1) |
| SiglusEngine | [SiglusKit](https://github.com/OWCramer/SiglusKit) | siglus_rs, patched |
| Luca System | [LucaKit](https://github.com/OWCramer/LucaKit) | Shiori's own interpreter (Swift) |
| CatSystem2 | [CatSystemKit](https://github.com/OWCramer/CatSystemKit) | Shiori's own interpreter (Swift), and the E-mote renderer KiriKit uses |

Movies use an LGPL build of FFmpeg ([shiori-ffmpeg](https://github.com/OWCramer/shiori-ffmpeg), see below). Steam sign-in, downloads and Steam Cloud are `Packages/SteamKit`.

## Local Games on iPhone and iPad

Choose **Continue Without Steam** on the welcome screen to open the main library. Shiori remembers that choice on this device. When you’re ready, choose **Settings → Connect Steam** to add your Steam library. Existing Steam sessions still open directly to the library, including when Steam is offline.

Tap **Import Game** in an empty library or **+** on Home or Visual Novels, then choose a folder or ZIP under **Import from Files**. Select a complete KiriKiri game with `data.xp3` at its root or inside a single enclosing folder. ZIP64 is supported. Installers, password-protected archives and symbolic links are unsupported. Only play [games you trust](SECURITY.md#games-and-patches).

Shiori copies each import into its own folder with separate saves and play history. Find local games on Home, in Visual Novels and Installed, and in Search. A folder icon marks local copies. When Steam is connected, choose **Filter → Source → Local Games** to see just those games. Open a game’s page to play it, view its files or delete the copy and its saves.

Tap **Open in Files** on the game page or **More (⋯) → Open Folder in Files** to see the installed copy. The game files are in `base` and your saves are in `saves`. If Files opens at its previous location, switch back to Shiori and try again. You can also follow the path under **Open in Files** or choose **More (⋯) → Copy Folder Name** and search for it in Files.

After a successful import, Shiori offers to find a title and cover. Edit the suggested name or enter a VNDB ID or link, tap **Search VNDB**, then preview a match and tap **Use Title & Cover**. Choose **Skip** to keep the import name and generated cover. The game stays in your library even if the search fails.

To add or change a match, tap **More (⋯)** beside **Play** and choose **Edit Title & Cover**. You can also use **More** on Home or press and hold a local game in the library. Search your library by either the matched title or the original import name. To undo a match, choose **Reset Title & Cover** in the editor.

Only submitting a search sends the query to [VNDB](https://api.vndb.org/kana). No account or API key is needed. Shiori shows covers with at least one rating and no flags for sexual content or violence. The selected title, cover and details (developer, release date, length and description) are stored with that import for offline use. Shiori leaves out any part of a description marked as a spoiler. For a game matched before Shiori kept these, tap **Get Details from VNDB** on its page. Artwork belongs to its respective creators.

Game files stay out of device backups. After you move to a new iPhone or restore one, each local game is still in Visual Novels with its saves, title and cover. Open its page and choose **Restore Game Files** to pick the same folder or ZIP again.

Imports stay on this device across Steam refreshes and sign-outs. They don’t use Steam ownership records, synced collections, cloud saves or player reports.

Importing a game checks its folder structure. Playback depends on the version of KiriKit included with Shiori.

Run `Scripts/check-local-games.sh` on a Mac with Xcode for generated import fixtures. An optional path to a trusted folder or ZIP adds a private import and reload test without running game scripts.

To preview a mixed library on the iOS simulator, launch a Debug build with `-ShioriScreenshotLibrary YES -ShioriLocalFixtures YES`. This creates an isolated offline library with three local entries, including a second edition of a Steam game. Search for **Cicada Hour** to see both copies. The sample titles contain no playable game data. Add `-ShioriSignInPreview welcome` to try the local onboarding flow offline. The preview remembers its choice separately from the real library.

## Building

Needs Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://github.com/OWCramer/shiori
cd shiori
Scripts/build-renpy-runtimes.sh    # Ren'Py, into Vendor/ (git-ignored)
Scripts/tv/build-renpy-tv.sh       # only for the Apple TV app
Scripts/generate-project.sh
open Shiori.xcodeproj
```

The other engines come prebuilt with their Swift packages, so there is nothing else to compile.

Set your own team in `Signing.local.xcconfig` (`DEVELOPMENT_TEAM = …`, not committed); the bundle and iCloud container IDs are Shiori's, so change them too for a build of your own.

The engine packages come from GitHub at the versions locked in `Scripts/Package.resolved`. To work on an engine and the app together, build its library as its README says, point the project at your checkout with a `project.local.yml` (git-ignored) and generate from it. A package uses the library in its own `Vendor/` instead of the released one when it's there:

```yaml
include: [project.yml]
packages:
  KiriKit:
    path: ../KiriKit
```

```sh
xcodegen generate --spec project.local.yml
```

KiriKit's engine is embedded separately (`Scripts/fetch-kirikit-engine.sh` says why), so link yours too:

```sh
rm -rf Engines/ShioriKrkr.xcframework
ln -s ../../KiriKit/Vendor/ShioriKrkr.xcframework Engines/
```

## Licence

Shiori is free software under the [Mozilla Public License 2.0](LICENSE). Third-party components keep their own licences; the app shows their notices in Settings › About › Acknowledgements (`App/Resources/Acknowledgements`).

FFmpeg, FriBidi and pygame_sdl2 are LGPL and linked statically. Each engine's release has the source its library was built from and the scripts that build it, so a modified copy can be linked into Shiori.

### FFmpeg (LGPL)

Shiori links FFmpeg n8.0.3 ([source](https://github.com/FFmpeg/FFmpeg/tree/n8.0.3)) statically, under the LGPL-2.1-or-later. [shiori-ffmpeg](https://github.com/OWCramer/shiori-ffmpeg) builds it with `--disable-everything --disable-autodetect` and only: demuxers asf, mpegps and mpegvideo; decoders wmv1, wmv2, wmv3, vc1, wmav1, wmav2, wmapro, wmalossless, mpeg1video, mpeg2video, mp2 and mp3; parsers mpegvideo and mpegaudio. No GPL, non-free or version-3 parts are enabled.

To relink Shiori with a modified FFmpeg: change the source and rebuild it as shiori-ffmpeg's README says, rebuild KiriKit's framework against it, then build the app with both as local checkouts, as above. On request, the FFmpeg source and build scripts for any released version are available from me@ocramer.com.

Shiori isn't affiliated with or endorsed by Valve. Steam is a trademark of Valve Corporation.

## Contact

me@ocramer.com · security issues: see [SECURITY.md](SECURITY.md)
