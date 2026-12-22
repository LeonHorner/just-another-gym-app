# Development

## Prerequisites

| Tool | Needed for | Version |
|---|---|---|
| Swift toolchain | `Core` on macOS, Linux or Windows | 6.4 (see [swift.org/install](https://www.swift.org/install/)) |
| Node.js | skill pointer sync, releases | 26 |
| Xcode | App build and run (macOS only) | as on the `macos-26` CI runner |
| XcodeGen | generating the Xcode project (macOS only) | latest (`brew install xcodegen`) |
| JDK + Android SDK | `Android/core` and `Android/app` | JDK 21 (toolchain 17), API 35 |

Without a Mac, all `Core` work happens locally; the app is built and tested by
CI on macOS runners (free for this public repository).

## Commands

```sh
# Core (any platform)
cd Core
swift build
swift test

# App (macOS)
xcodegen generate --spec App/project.yml
open App/JustAnotherGymApp.xcodeproj

# Android (any platform with JDK 21 and Android SDK)
cd Android
./gradlew --no-daemon :core:test :app:testDebugUnitTest :app:assembleDebug

# Agent skill pointers
node tools/sync-claude-skills.mjs          # after changing .agents/skills
node tools/sync-claude-skills.mjs --check  # what CI runs
```

## Continuous integration

`.github/workflows/ci.yml` runs on every pull request and on `main`:

| Job | Runner | What it checks |
|---|---|---|
| Core tests | `ubuntu-24.04`, Swift container | `swift build` and `swift test` in `Core/`, including the progression cases |
| App build | `macos-26` | generates the project with XcodeGen, builds the app for the iOS Simulator and runs `JustAnotherGymAppTests` |
| Android build & tests | `ubuntu-24.04` | runs `:core:test`, `:app:testDebugUnitTest` and `:app:assembleDebug` in `Android/` |
| Spec files | `ubuntu-24.04` | every JSON file in `spec/` parses |
| Agent skill pointers | `ubuntu-24.04` | `.claude/skills` is in sync |
| Dependency review | `ubuntu-24.04` | pull requests only: no vulnerable or AGPL-incompatible runtime dependencies (release tooling excluded, see the config) |
| `ci` | `ubuntu-24.04` | aggregates all jobs; required status check |

`pr-title` checks the Conventional Commit title of pull requests.

## Building an unsigned IPA for sideloading

`.github/workflows/build-ipa.yml` builds an unsigned `Release` device archive on
`macos-26` without any signing secrets and uploads the artifact
`JustAnotherGymApp-unsigned-ipa` (retained for 30 days):

- **Automatic:** runs on pushes to `main` touching `App/`, `Core/` or the
  workflow file itself.
- **Manual:** run anytime via **Actions → Build IPA → Run workflow**.

To sideload from Windows, Linux or macOS, download and unzip the artifact to get
`JustAnotherGymApp.ipa`, then sign and install it locally with a sideloading tool
such as Sideloadly or SideStore (keep app extensions so the Rest Timer Live
Activity is included). The device must run iOS 26 or later.

## Building an APK for Android sideloading

`.github/workflows/build-apk.yml` builds and tests the Android app on
`ubuntu-24.04` and uploads the artifact `JustAnotherGymApp-apk` (retained for
30 days):

- **Automatic:** runs on pushes to `main` touching `Android/`, `spec/` or the
  workflow file itself.
- **Manual:** run anytime via **Actions → Build APK → Run workflow**.

Download and unzip the artifact to install `JustAnotherGymApp.apk` on Android 10
(API 29) or later.

## Repository settings

The rulesets in `.github/rulesets/` are the reference for the GitHub settings.
They are applied manually under Settings → Rules → Rulesets (import the JSON
files); changes to the files do not apply themselves.

## Test data

Test data is synthetic. Never commit real exports, screenshots with real
training data or anything that identifies a person.
