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

The owner starts the **Release** workflow manually on `main`. It creates the
tag `vX.Y.Z` and a GitHub Release with generated notes; it never commits to
`main`. Only the repository owner can run it.

## App Store and TestFlight

Not set up yet. Uploading builds requires an Apple Developer Program
membership of the publisher, an App Store Connect API key and signing assets as
secrets of a protected environment. The upload workflow will run only from
`main` or manually by the owner, never on pull requests. The marketing version
in `App/project.yml` matches the release tag.
