# Releasing

## Versions

Versions follow [Semantic Versioning](https://semver.org/) and are derived
from the Conventional Commit titles of squash-merged pull requests by
[semantic-release](https://semantic-release.gitbook.io/):

| Title | Release |
|---|---|
| `fix: …`, `perf: …` | patch |
| `feat: …` | minor |
| `!` after the type or a `BREAKING CHANGE:` paragraph | major |
| `docs`, `test`, `build`, `ci`, `chore`, `refactor` | none |

A breaking change for this app means: an export or backup that older versions
cannot read, or a behavior change users must adapt to. Use it intentionally.

## Creating a release

The owner starts the **Release** workflow manually on `main` and picks a
channel:

- **`stable`**: publishes a regular release `vX.Y.Z` as the latest release.
- **`beta`** (default): publishes a GitHub pre-release `vX.Y.Z-beta.N` (incrementing `N`
  automatically for each beta of that base version) without moving the
  `releases/latest` links.

Two switches approve the size of the release, for both channels:

| Switch | Default | Needed for |
|---|---|---|
| Approve a minor release (`allow_minor`) | on | a new minor version, for example `1.1.0`, and the first stable version `1.0.0` |
| Approve a major release (`allow_major`) | off | a new major version, for example `2.0.0` |

Patch releases need no approval. Without the approval the workflow stops before
the builds and names the switch. Check an unexpected major release before you
approve it: it means that a commit is marked as a breaking change. Betas do not
count as earlier releases, so until `1.0.0` is published the size depends on all
commits so far: with `feat` commits it is a minor release, and a breaking change
makes it a major one, while the version stays `1.0.0`.

Only the repository owner can run it. The workflow

1. checks that CI succeeded for the commit (waiting while it is still running) and that the Android release key is
   available, determines the next version and checks its approval,
2. builds the unsigned iOS IPA and the signed Android APK with that version
   (iOS uses the numeric base `X.Y.Z` as `CFBundleShortVersionString` because
   Apple rejects pre-release suffixes there, while the commit-count build number
   stays unique; the settings show the full version from `AppDisplayVersion`),
3. creates the tag and a GitHub Release with generated notes and both files.

If a check or build fails, nothing is published. The workflow never commits to
`main`. Pull requests may be merged while it runs: the release belongs to the
commit it was started for.

The first and the last step are the shared actions of
[Gantryline](https://github.com/LeonHorner/gantryline), which arrive
as pull requests when they change.

The version comes from the release, not from the source: the values in
`App/project.yml` and `Android/app/build.gradle.kts` apply to other
builds only, which show the suffix `-dev`. The build number is the number of
commits on `main`.

## Release assets

The file names stay the same in every release, so these links always lead to
the latest **stable** version (GitHub skips pre-releases for `latest`):

- <https://github.com/LeonHorner/just-another-gym-app/releases/latest/download/JustAnotherGymApp.ipa>
- <https://github.com/LeonHorner/just-another-gym-app/releases/latest/download/JustAnotherGymApp.apk>

The IPA is unsigned; users sign it themselves when sideloading (see
[development](development.md#building-an-unsigned-ipa-for-sideloading)).
A signed build for registered iPhones is made
[on a Mac](development.md#building-for-registered-iphones-ad-hoc) and is not a
release asset.

## Android release key

Android installs an update only if it is signed with the same key as the
installed app. The key is created once and never replaced. If it is lost, users
have to uninstall the app, which deletes its data, before they can install a new
version.

Create the key once, in Git Bash on Windows. The password is generated:

```sh
mkdir -p ~/gym-key && cd ~/gym-key
export PW=$(openssl rand -hex 24)
MSYS_NO_PATHCONV=1 openssl req -x509 -newkey rsa:4096 -sha256 -days 10000 -nodes \
  -subj "/CN=Just Another Gym App" -keyout key.pem -out cert.pem
openssl pkcs12 -export -name justanothergymapp -inkey key.pem -in cert.pem \
  -out release.p12 -passout env:PW
openssl base64 -A -in release.p12 -out release.txt
echo -n "$PW" > password.txt
rm key.pem cert.pem
```

Add two repository secrets under Settings → Secrets and variables → Actions:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | content of `release.txt` |
| `ANDROID_KEYSTORE_PASSWORD` | content of `password.txt` |

Keep `release.p12` and the password in a safe place outside the repository and
delete the directory. APK builds of `main` use the same key, so they can be
updated to a release. Pull request builds never receive it and are signed with a
temporary debug key.

## App stores

Not planned for now. Uploading to the App Store or TestFlight would require an
Apple Developer Program membership of the publisher, an App Store Connect API key
and signing assets as secrets of a protected environment, used only by a workflow
that runs from `main` or manually by the owner, never on pull requests.
