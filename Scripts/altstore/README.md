# Shiori for AltStore Classic

This opt-in iPhone and iPad build is for [AltStore Classic](https://faq.altstore.io/developers/distribute-with-altstore-classic). It contains the player and its runtimes. Sign in to Steam to download games you own. There is no bundled game, Steam account or Apple provisioning profile.

## Install and update

1. Set up [AltStore Classic and AltServer](https://faq.altstore.io/altstore-classic/how-to-install-altstore-macos) and keep AltServer reachable.
2. Add the distributor’s HTTPS source URL in AltStore’s Sources screen and install Shiori. To try a standalone build, save `Shiori.ipa` to Files and select it with **+** in **My Apps**.
3. Use **Refresh All** to renew the signature. Use the same source and signing account for updates. Check the existing game and load a known save after updating.

Treat a switch between signing accounts, TestFlight and sideloaded builds as a possible change of app identity. Back up saves under **Files → On My iPhone → Shiori** before switching. Cancel any request to replace an installation you want to keep. Removing the app can remove its local data.

AltStore re-signs the app. This build uses local saves and supports Steam Cloud where the game and engine allow it. It omits iCloud Documents, App Attest player reports and the increased memory entitlement. Large games may have less memory available. If signing changes the bundle identifier, downloads pause in the background and resume when you return. The normal Xcode and TestFlight builds retain their capabilities.

## Build a candidate

Start in a fresh clone on Apple Silicon with Xcode 27.1 or newer (iOS 27.1 SDK, deployment target iOS 26), XcodeGen, CMake, Ninja, NASM, Bison 3.8.2 or newer (`brew install bison`), Python 3.9 or newer and stable Rust. The engine build scripts expect Xcode in `/Applications/Xcode.app`. Use a path without spaces. For public builds use a neutral checkout path such as a fresh directory under `/private/tmp`. Native dependencies can embed paths in diagnostics.

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
python3 -B -m unittest discover -s Scripts/altstore -v
Scripts/altstore/prepare.sh
Scripts/altstore/build.sh
```

Preparation rebuilds the iOS frameworks in the ignored `Vendor` directory. The native engine checkouts and the generated Xcode project use `Scripts/Package.resolved`. Each native release tag must match its full commit SHA. When Shiori provides `Scripts/build-kirikit.sh`, preparation uses it with the same lock and packaging checks the embedded framework.

To update the lock, resolve the desired dependencies in Xcode, review the changes and copy `Shiori.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` to `Scripts/Package.resolved`. Rebuild from a clean checkout after a dependency change.

The build script generates an isolated Xcode project, defines `SHIORI_ALTSTORE` and signs the device binaries ad hoc without a developer identity. It checks the archive, signatures, entitlements, notices, privacy manifests and required engines. Its output is `build/altstore/export/{Shiori.ipa,Icon.png,SHA256SUMS}`. The default build number is the commit count. Pass a higher positive integer to `build.sh` for another build of the same revision.

The **AltStore Classic** Actions workflow does the same on demand. Run it manually when the workflow is on the default branch, or push a dedicated `build-altstore-*` tag to build a branch on a fork with Actions enabled. It only uploads a short-lived candidate artifact. It cannot edit GitHub releases or the source feed.

## Publish an update

Use one stable HTTPS URL for the [source](https://faq.altstore.io/developers/make-a-source) and distinct permanent URLs for the IPA of each release. A GitHub prerelease can host each build. Avoid a link to the latest release or a temporary Actions download. Use the same source identifier and signing identity for subsequent builds.

From the repository root, set the publisher and intended download location. Here is an example for a staging channel on a fork.

```sh
out=build/altstore/export
repo=example/shiori
tag=altstore-0.1.0-349
assets="https://github.com/$repo/releases/download/$tag"
(cd "$out" && shasum -a 256 -c SHA256SUMS)
python3 -B Scripts/altstore/source.py --ipa "$out/Shiori.ipa" \
    --name "Shiori Preview" --identifier org.example.shiori.preview \
    --developer-name "Example" --icon-url "$assets/Icon.png" \
    --download-url "$assets/Shiori.ipa" --output "$out/altstore.json"
```

For every subsequent release include `--previous path/to/published/altstore.json`. The generator copies the previous history and prepends the new version. It rejects duplicate, older or mismatched entries. The package supplies the build, version, minimum iOS, byte count, bundle ID and privacy strings. Only use an IPA checked by the build script. The feed declares no entitlements.

Before distributing a candidate, review [the licences and rebuild instructions](../../README.md#licence). Make the exact player revision, notices, corresponding third-party sources, patches and relinking materials available with the release, including the Ren’Py iOS library inputs. Keep Apple credentials, game content and user data out of all assets.

Upload the versioned assets first. Check the public IPA against `SHA256SUMS` and verify that its icon is reachable. Publish `altstore.json` at the stable source URL last. For example, a separate branch containing only the feed can serve it at `https://raw.githubusercontent.com/OWNER/REPO/altstore-source/altstore.json`. Leave previous IPA URLs available for older devices.

For a device test, check first install, Steam sign-in, a small download, launch, save, quit and load. Then refresh in AltStore and update from a second build with the same bundle ID. Verify the installed game, save and Steam session survive, and the app offers no iCloud Documents or reporting controls.
