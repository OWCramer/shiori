# Shiori

A player for the visual novels you own, on iPhone, iPad and Apple TV. Connect Steam to download your PC games, or start with games from Files on iPhone and iPad. Play with touch, a keyboard and pointer, or a controller.

Shiori doesn't include or sell any games, and this repository holds no game content. On iPhone and iPad, Local Games also plays compatible KiriKiri games you own outside Steam.

[Join the TestFlight beta](https://testflight.apple.com/join/p6CHjMne) · [Website](https://ocramer.com/apps/shiori) · [Support](https://ocramer.com/apps/shiori/support) · [Privacy Policy](https://ocramer.com/apps/shiori/privacy) · [Compatibility](https://compat.ocramer.com) · [Patches](https://github.com/OWCramer/shiori-patches)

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

Movies use an LGPL build of FFmpeg (`Scripts/ffmpeg`, see below). Steam sign-in, downloads and Steam Cloud are `Packages/SteamKit`.

## Local Games on iPhone and iPad

Choose **Continue Without Steam** on the welcome screen to open the main library. Shiori remembers that choice on this device. When you’re ready, choose **Settings → Connect Steam** to add your Steam library. Existing Steam sessions still open directly to the library, including when Steam is offline.

Tap **Import Game** in an empty library or **+** on Home or Visual Novels, then choose a folder or ZIP under **Import from Files**. Select a complete KiriKiri game with `data.xp3` at its root or inside a single enclosing folder. ZIP64 is supported. Installers, password-protected archives and symbolic links are unsupported. Only play [games you trust](SECURITY.md#games-and-patches).

Shiori copies each import into its own folder with separate saves and play history. Find local games on Home, in Visual Novels and Installed, and in Search. A folder icon marks local copies. When Steam is connected, choose **Filter → Source → Local Games** to see just those games. Open a game’s page to play it, view its files or delete the copy and its saves.

Tap **Open in Files** on the game page or **More (⋯) → Open Folder in Files** to see the installed copy. The game files are in `base` and your saves are in `saves`. If Files opens at its previous location, switch back to Shiori and try again. You can also follow the path under **Open in Files** or choose **More (⋯) → Copy Folder Name** and search for it in Files.

After a successful import, Shiori offers to find a title and cover. Edit the suggested name or enter a VNDB ID or link, tap **Search VNDB**, then preview a match and tap **Use Title & Cover**. Choose **Skip** to keep the import name and generated cover. The game stays in your library even if the search fails.

To add or change a match, tap **More (⋯)** beside **Play** and choose **Edit Title & Cover**. You can also use **More** on Home or press and hold a local game in the library. Search your library by either the matched title or the original import name. To undo a match, choose **Reset Title & Cover** in the editor.

Only submitting a search sends the query to [VNDB](https://api.vndb.org/kana). No account or API key is needed. Shiori shows covers with at least one rating and no flags for sexual content or violence. The selected title and cover are stored with that import for offline use. Artwork belongs to its respective creators.

Imports stay on this device across Steam refreshes and sign-outs. They don’t use Steam ownership records, synced collections, cloud saves or player reports.

Some encrypted editions need the [optional Hx reader](#optional-hx-support-for-local-imports). Check the edition before deleting the original files.

Run `Scripts/check-local-games.sh` on a Mac with Xcode for generated import fixtures. An optional path to a trusted folder or ZIP adds a private import and reload test without running game scripts.

To preview a mixed library on the iOS simulator, launch a Debug build with `-ShioriScreenshotLibrary YES -ShioriLocalFixtures YES`. This creates an isolated offline library with three local entries, including a second edition of a Steam game. Search for **Cicada Hour** to see both copies. The sample titles contain no playable game data. Add `-ShioriSignInPreview welcome` to try the local onboarding flow offline. The preview remembers its choice separately from the real library.

## Building

Needs Xcode 26 or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen), and for the engine frameworks CMake, Ninja and Rust (`rustup target add aarch64-apple-ios aarch64-apple-ios-sim`).

The engine frameworks are prebuilt into `Vendor/` (git-ignored) by each repository's scripts. Check the repositories out side by side:

```sh
git clone https://github.com/OWCramer/shiori
git clone https://github.com/OWCramer/KiriKit
git clone https://github.com/OWCramer/SiglusKit
git clone https://github.com/OWCramer/LucaKit
```

Then build each one (every script is safe to re-run):

```sh
(cd shiori && Scripts/ffmpeg/fetch-ffmpeg.sh && Scripts/ffmpeg/build-ios-ffmpeg.sh)
(cd KiriKit && Scripts/krkr2/fetch.sh && Scripts/krkr2/build-framework.sh)
(cd SiglusKit && Scripts/siglus/fetch-siglus.sh && Scripts/siglus/build-ios-framework.sh)
(cd LucaKit && Scripts/luca/fetch-vpx.sh && Scripts/luca/build-ios-vpx.sh)
(cd shiori && Scripts/build-renpy-runtimes.sh && Scripts/tv/build-renpy-tv.sh)
cp -R KiriKit/Vendor/ShioriKrkr.xcframework SiglusKit/Vendor/ShioriSiglus.xcframework LucaKit/Vendor/ShioriVPX.xcframework shiori/Vendor/
```

Then generate the project and open it:

```sh
cd shiori
xcodegen generate
open Shiori.xcodeproj
```

Set your own team in `Signing.local.xcconfig` (`DEVELOPMENT_TEAM = …`, not committed); the bundle and iCloud container IDs are Shiori's, so change them too for a build of your own.

The engine packages resolve from GitHub by version. To work on an engine and the app together, point the project at your checkouts with a `project.local.yml` (git-ignored) and generate from it:

```yaml
include: [project.yml]
packages:
  KiriKit:
    path: ../KiriKit
```

```sh
xcodegen generate --spec project.local.yml
```

### Optional Hx support for local imports

The standard KiriKit framework supports ordinary imports. Some KiriKiri Z editions also need an Hx reader and the original Windows executable next to the archives. If the reader is missing, Shiori explains this when you try to play the game. Steam launches keep their existing archive checks.

To try the reader, use a separate checkout for this build. The [companion KiriKit revision](https://github.com/nVitius/KiriKit/commit/36607a0f293b348246d95c6567981108afad9a1d) adds the native reader behind a build flag. Shiori looks up the optional entry point at runtime, so the Swift package in `project.yml` stays unchanged.

After building Shiori’s other dependencies, including FFmpeg, run these commands from the Shiori root on an Apple Silicon Mac with Python 3, Bison 3.8.2 or newer and stable Rust. Build the device and simulator slices together to produce the XCFramework.

```sh
(
    set -e
    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
    export SHIORI_FFMPEG="$PWD"
    git clone https://github.com/nVitius/KiriKit.git build/KiriKit-local-hx
    cd build/KiriKit-local-hx
    git checkout --detach 36607a0f293b348246d95c6567981108afad9a1d
    Scripts/krkr2/fetch.sh arm64-ios arm64-ios-simulator
    SHIORIKRKR_LOCAL_HX=1 Scripts/krkr2/build-framework.sh device simulator
    for slice in ios-arm64 ios-arm64-simulator; do
        xcrun nm -gU "Vendor/ShioriKrkr.xcframework/$slice/ShioriKrkr.framework/ShioriKrkr" | grep -w _shiorikrkr_probe_local_hx
    done
    ditto Vendor/ShioriKrkr.xcframework "$SHIORI_FFMPEG/Vendor/ShioriKrkr.xcframework"
)
```

Clean the Shiori build folder in Xcode and rebuild. To return to the standard reader, copy the original KiriKit framework back into `Vendor` and clean the build folder again. See the [reader documentation](https://github.com/nVitius/KiriKit/blob/36607a0f293b348246d95c6567981108afad9a1d/README.md#optional-local-hx-reader) for supported layouts, dependency selection and tests.

## Licence

Shiori is free software under the [Mozilla Public License 2.0](LICENSE). Third-party components keep their own licences; the app shows their notices in Settings › About › Acknowledgements (`App/Resources/Acknowledgements`).

FFmpeg, FriBidi and pygame_sdl2 are LGPL and linked statically: the build scripts above rebuild them from source, so a modified copy can be linked into Shiori.

### FFmpeg (LGPL)

Shiori links FFmpeg n8.0.3 ([source](https://github.com/FFmpeg/FFmpeg/tree/n8.0.3)) statically, under the LGPL-2.1-or-later. `Scripts/ffmpeg/fetch-ffmpeg.sh` fetches that tag and `Scripts/ffmpeg/build-ios-ffmpeg.sh` builds it (`build-ffmpeg-macos.sh` for KiriKit's Mac harness) with `--disable-everything --disable-autodetect` and only: demuxers asf, mpegps and mpegvideo; decoders wmv1, wmv2, wmv3, vc1, wmav1, wmav2, wmapro, wmalossless, mpeg1video, mpeg2video, mp2 and mp3; parsers mpegvideo and mpegaudio. No GPL, non-free or version-3 parts are enabled.

To relink Shiori with a modified FFmpeg: change the source fetched into `Vendor/ffmpeg`, rerun `build-ios-ffmpeg.sh` (it writes `Vendor/ShioriFFmpeg.xcframework`), rebuild KiriKit and SiglusKit's frameworks as above so they pick it up, then rebuild the app. On request, the FFmpeg source and build scripts for any released version are available from me@ocramer.com.

Shiori isn't affiliated with or endorsed by Valve. Steam is a trademark of Valve Corporation.

## Contact

me@ocramer.com · security issues: see [SECURITY.md](SECURITY.md)
