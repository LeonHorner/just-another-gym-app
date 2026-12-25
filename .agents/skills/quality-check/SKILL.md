---
name: quality-check
description: Run the same checks as CI locally and fix their findings before committing or opening a pull request in Just Another Gym App. Use before every commit that is handed over, when CI fails, or when build, test, formatting, spec or skill-sync findings need to be resolved.
---

# Quality check

CI is the reference; these commands reproduce it locally. Run the parts
affected by the change, and everything that can run on your platform before
marking a pull request ready.

## Core (`Core/`, any platform)

| Step | Command | Fix |
|---|---|---|
| Build without warnings | `swift build -Xswiftc -warnings-as-errors` | Fix the code; do not silence a warning without a comment explaining why the code is correct |
| Tests, including progression cases | `swift test` | Fix the code or, if the expectation is wrong, the test with a stated reason |
| Formatting of `Core/` and `App/` (configuration in `.swift-format`), from the repository root | `swift format lint --strict --recursive Core App` | `swift format --in-place --recursive Core App` |

## App (macOS only)

| Step | Command | Fix |
|---|---|---|
| Generate the project | `xcodegen generate --spec App/project.yml` | Fix `App/project.yml`; never commit the `.xcodeproj` |
| Build for the simulator | `xcodebuild -project App/JustAnotherGymApp.xcodeproj -scheme JustAnotherGymApp -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build` | Fix the code |
| Texts follow the app language (any platform) | `node tools/app-texts/check-app-texts.mjs` | Use `String(appLocalized:)` and `AppFormatting.formatDate` |
| Missing translations | Open `App/Resources/Localizable.xcstrings` in Xcode; every string has German and English | Add the translation |

Without a Mac, push the branch and let the `App build` CI job run; state in the
pull request that the app was not built locally.

## Spec (`spec/`)

| Step | Command | Fix |
|---|---|---|
| JSON is valid | `python3 -m json.tool spec/export.schema.json > /dev/null` and the same for `spec/progression/cases.json` | Fix the syntax |

## Agent skills

| Step | Command | Fix |
|---|---|---|
| Claude Code skill pointers | `node .agents/sync-skills.mjs --check` | `node .agents/sync-skills.mjs` |

## Security findings

**Secret scan** fails when a commit contains credentials. Revoke a real one
first and tell the maintainer; list a false positive by its fingerprint from the
log in `.gitleaksignore`.

**Dependency review** fails when a pull request adds a dependency with a high
or critical vulnerability or an AGPL-incompatible license: choose a patched
version or another dependency. Never add the package to an allow list without
maintainer approval.
