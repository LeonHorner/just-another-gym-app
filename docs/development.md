# Development

## Prerequisites

| Tool | Needed for | Version |
|---|---|---|
| Swift toolchain | `Core` on macOS, Linux or Windows | 6.4 (see [swift.org/install](https://www.swift.org/install/)) |
| Node.js | skill pointer sync, releases | 26 |
| Xcode | App build and run (macOS only) | as on the `macos-26` CI runner |
| XcodeGen | generating the Xcode project (macOS only) | latest (`brew install xcodegen`) |
| JDK + Android SDK | `Android/core` and `Android/app` | JDK 21 (toolchain 17), API 37 |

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
./gradlew --no-daemon spotlessCheck :core:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug

# Agent skill pointers
node .agents/sync-skills.mjs          # after changing .agents/skills
node .agents/sync-skills.mjs --check  # what CI runs
```

## Continuous integration

`.github/workflows/ci.yml` runs on every pull request and on `main`. Pull
requests run the platform jobs (Core, App, Android) only when their files changed;
`main` runs all of them unless the pull request already tested the same files, see
below:

| Job | Runner | What it checks | Pull requests touching |
|---|---|---|---|
| Core tests | `ubuntu-24.04`, Swift container | `swift build` and `swift test` in `Core/`, including the progression cases | `Core/`, `spec/` |
| Swift format | `ubuntu-24.04`, Swift container | `swift format lint --strict` with `.swift-format` | `Core/`, `App/`, `spec/` |
| App build | `macos-26` | generates the project with XcodeGen, builds the app and runs `JustAnotherGymAppTests` | `App/`, `Core/` |
| Android build & tests | `ubuntu-24.04` | runs `spotlessCheck` (format; `./gradlew spotlessApply` fixes it), `:core:test`, `:app:testDebugUnitTest` (with the Robolectric UI tests), `:app:lintDebug` and `:app:assembleDebug` in `Android/` | `Android/`, `spec/`, `Core/Tests/` |
| Spec files | `ubuntu-24.04` | every JSON file in `spec/` parses | all |
| Agent skill pointers | `ubuntu-24.04` | `.claude/skills` is in sync | all |
| Release tools | `ubuntu-24.04` | tests of the version of builds without a release | all |
| Secret scan | `ubuntu-24.04` | no credentials in the Git history (gitleaks) | all |
| Dependency review | `ubuntu-24.04` | pull requests only: no vulnerable or AGPL-incompatible runtime dependencies | all |
| `ci` | `ubuntu-24.04` | aggregates all jobs; required status check | all |

After a merge, `main` does not repeat the platform jobs if the squash commit has
exactly the files and the parent commit that the last CI run of the pull request
tested, and that run succeeded with every job the changed files need. Jobs that
the pull request skipped are covered by the commit before, so its CI run on `main`
must have succeeded too. In every other case, also when GitHub does not answer,
`main` runs all platform jobs. The summary of the CI run says which case applied.
This works only for pull requests that were up to date with `main` when they were
tested. `ci` succeeds on the `main` commit in both cases, so a release can start.

The comparison is the shared action `reuse-checks` of
[Gantryline](https://github.com/LeonHorner/gantryline).

A change to `ci.yml` runs every job. The App job builds
only for the Simulator it tests on. Do not boot the Simulator during the build:
on the runners that slows the build down by more than the boot takes.

`pr-title` checks the Conventional Commit title of pull requests.

## Building an unsigned IPA for sideloading

Released builds are attached to the
[GitHub Releases](https://github.com/LeonHorner/just-another-gym-app/releases/latest);
the workflow artifacts below are for trying out a pull request before it is
merged. To find them, open the check **Build unsigned IPA** or **Build Android
APK** of the pull request and then the summary of that run (GitHub login needed).

These builds show the next version after the latest stable release and the number
of commits on `main`, for example `1.1.0-pr.125 (360)` for a pull request and
`1.1.0-dev (360)` for `main`. Local builds always show `1.0.0-dev (1)`.

`.github/workflows/build-ipa.yml` builds an unsigned `Release` device archive on
`macos-26` without any signing secrets and uploads the artifact
`JustAnotherGymApp-unsigned-ipa` (retained for 30 days):

- **Automatic:** runs on pull requests touching `App/`, `Core/`, the standard
  exercises in `spec/` or the workflow file itself.
- **Manual:** run anytime via **Actions → Build IPA → Run workflow**.

To sideload from Windows, Linux or macOS, download and unzip the artifact to get
`JustAnotherGymApp.ipa`, then sign and install it locally with a sideloading tool
such as Sideloadly or SideStore (keep app extensions so the Rest Timer Live
Activity is included). The device must run iOS 26 or later.

## Building for registered iPhones (ad hoc)

`tools/release/build-ad-hoc.sh` builds a release on a Mac and signs it for the
iPhones registered in an Apple Developer Program membership. It installs from a
link, without a cable, SideStore or an upload to Apple. The build stops working
when its provisioning profile expires, after at most one year.

Prepare once in the developer account:

1. Register the iPhones under **Devices**.
2. Create the App ID of the app with HealthKit and a second one with the suffix
   `.RestTimerLiveActivity`. An identifier belongs to one team only, so a team
   other than the maintainer's needs its own.
3. Create an Apple Distribution certificate and an ad hoc profile for each App ID.
   Install them on the Mac.

Git ignores the file `.env.ad-hoc` with the values. Never commit it:

```sh
AD_HOC_TEAM_ID=YOURTEAMID
AD_HOC_BUNDLE_ID=com.example.gym
AD_HOC_APP_PROFILE="Gym ad hoc"
AD_HOC_LIVE_ACTIVITY_PROFILE="Gym Live Activity ad hoc"
AD_HOC_URL=https://apps.example.com/gym
```

For each release, in a checkout of its own because the generated project keeps
these signing settings:

```sh
git fetch --tags && git checkout v1.2.3
tools/release/build-ad-hoc.sh
```

Upload the `.ipa` and `manifest.plist` from `build/ad-hoc` to `AD_HOC_URL` and open
the printed `itms-services` link in Safari on the iPhone. The address needs a
trusted certificate, and iOS downloads both files without the login of a web page.

A build with another team or bundle identifier is another app for iOS. Move the
data once with a backup; later builds with the same values keep it.

## Building an APK for Android sideloading

`.github/workflows/build-apk.yml` builds the Android app on `ubuntu-24.04` and
uploads the artifact `JustAnotherGymApp-apk` (retained for 30 days). Manual
builds of `main` are signed with the
[release key](releasing.md#android-release-key). Pull requests get no secrets, so
their APK has a temporary debug key: uninstall the installed app first, and
export a backup before if you want to keep its data.

- **Automatic:** runs on pull requests touching `Android/`, `spec/` or the
  workflow file itself.
- **Manual:** run anytime via **Actions → Build APK → Run workflow**.

Download and unzip the artifact to install `JustAnotherGymApp.apk` on Android 10
(API 29) or later.

## Repository settings

The settings follow the standard of
[Gantryline](https://github.com/LeonHorner/gantryline#repository-settings). Its
script shows and corrects differences; change the standard there.

## Test data

Test data is synthetic. Never commit real exports, screenshots with real
training data or anything that identifies a person.
