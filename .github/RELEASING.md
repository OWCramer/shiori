# Releasing

1. Merge work into `main` with [Conventional Commit](https://www.conventionalcommits.org) titles: `feat: …` (next minor version) or `fix: …` (next patch). Other commits ship too but don't start a release or appear in the notes.
2. Release Please keeps a release PR open with the next version and its changelog.
3. Merge that PR. It makes the GitHub release, and `ship.yml` builds the app once and sends it out:

| Channel | What it gets |
|---|---|
| GitHub release | `Shiori.ipa` (unsigned) and its checksum |
| AltStore | a new version in <https://owcramer.github.io/shiori/altstore.json> |
| TestFlight | the same build, signed, for internal testers and the `TESTFLIGHT_GROUPS` groups |

All three have the same code, build number (when it was built, UTC, as `202612280415`) and engines. The unsigned app has one extra Info.plist key, `ShioriSideloaded`, which turns off iCloud saves and compatibility reports: both need Shiori's own signature.

## Internal builds

Label a pull request `internal` before merging it, and the merge sends `main` to TestFlight's internal testers: no release, no external testers, no review. The Internal TestFlight workflow does the same for current `main` when run by hand. The app shows the last release's version; the build number tells the builds apart.

## TestFlight's version

TestFlight builds are all version 0.1.0 with a rising build number, so that a release doesn't start a new version for Apple to review in full. Apple can still choose to review any build for external testers; internal testers never wait. The app and TestFlight's notes show the real version. The version is `TESTFLIGHT_VERSION` in `Scripts/release/sign-for-testflight.sh`; it has to go up once 0.1.0 is live on the App Store.

## Going to 1.0

Breaking changes (`feat!: …`) only raise the minor version before 1.0, so 1.0 is a choice: merge a commit whose message ends with the line `Release-As: 1.0.0`. The next release PR is then 1.0.0, and GitHub, the IPA and AltStore all say 1.0.0.

For TestFlight or the App Store to say 1.0 too, set `TESTFLIGHT_VERSION` to the version in App Store Connect in the same change. Its first build gets a full TestFlight review. Once that version is live on the App Store, set the next one.

## If a channel fails

Re-run the failed jobs from the run's page: the channels don't depend on each other, apart from AltStore, which needs the IPA on the release. To ship a release again from scratch, run the Ship workflow with its tag. It gets a new build number, so every channel takes it.

## Engines

KiriKit, SiglusKit, LucaKit and shiori-ffmpeg publish their native libraries prebuilt, with the source they were built from, on their own GitHub releases. Shiori downloads them and never compiles them. To release one, run its Release workflow with the new version.

`Scripts/Package.resolved` locks the engine versions for every build. After an engine release, run `Scripts/generate-project.sh --update` and commit the lock.

The Ren'Py runtimes are the exception: they are linked here from Ren'Py's own prebuilt libraries, and cached.

## Setup, once

Settings › Actions › General: allow GitHub Actions to create pull requests.

Repository secrets, as in AzuraCast Radio:

| Secret | |
|---|---|
| `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` | an App Store Connect API key with App Manager access |
| `APP_STORE_CONNECT_PRIVATE_KEY` | its `.p8` file, base64 |
| `BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD` | the Apple Distribution certificate and key as a `.p12`, base64, and its password |

Repository variable `TESTFLIGHT_GROUPS`: external group names, comma separated. Empty means internal testers only.
