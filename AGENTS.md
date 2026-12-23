# Agent instructions

AGENTS.md is the single instruction file for AI coding agents in this
repository. Do not add tool-specific instruction files such as CLAUDE.md.
Shared agent skills live in `.agents/skills/` and are edited only there.
Claude Code discovers skills only in `.claude/skills/`, so that directory holds
generated pointers: after adding, renaming or removing a skill, or changing its
`name` or `description`, run `node tools/sync-claude-skills.mjs` and commit the
result. CI fails when the pointers are out of date.

## Project overview

Just Another Gym App is a local-first strength training app for iOS: guided
training days, deterministic weight suggestions, gym-specific exercise variants
and statistics, with no account and no server. Read
[requirements](docs/requirements.md) for what the app does,
[architecture](docs/architecture.md) before structural changes and
[development](docs/development.md) for setup and commands.

## Repository map

- `Core/`: Swift package `GymCore` with all domain logic (progression,
  statistics, import, export). No SwiftUI, SwiftData or other Apple-only
  frameworks; it must build and test on Linux and Windows.
- `App/`: iOS app (SwiftUI, SwiftData, ActivityKit). `App/project.yml` is the
  source of truth for the Xcode project; the `.xcodeproj` is generated and never
  committed.
- `Android/`: Native Android app (`Android/app`, Kotlin + Jetpack Compose +
  Material 3) and pure Kotlin JVM domain engine (`Android/core`) verified
  against `spec/`.
- `spec/`: `export.schema.json` (export and backup format) and
  `progression/cases.json` (normative progression test cases).
- `docs/`: requirements, architecture and decisions, development, releasing,
  UX.

## Skills

Use the skills that match the work. Start every issue with
[implement-issue](.agents/skills/implement-issue/SKILL.md).

| Skill | Use it when |
|---|---|
| [implement-issue](.agents/skills/implement-issue/SKILL.md) | implementing an issue, feature or bug fix (test-driven workflow and self-review) |
| [testing](.agents/skills/testing/SKILL.md) | writing or reviewing tests |
| [quality-check](.agents/skills/quality-check/SKILL.md) | before handing over a commit or pull request, or when CI fails |
| [progression-rules](.agents/skills/progression-rules/SKILL.md) | working on weight suggestions, working weight, stagnation or anything that reads training history |
| [data-migration](.agents/skills/data-migration/SKILL.md) | changing the SwiftData schema or stored data |
| [export-format](.agents/skills/export-format/SKILL.md) | changing the export, backup or AI exchange format, or an importer |
| [ios-feature](.agents/skills/ios-feature/SKILL.md) | adding or changing app code (structure, SwiftUI, SwiftData, translations, Live Activity) |
| [android-feature](.agents/skills/android-feature/SKILL.md) | adding or changing Android code (`Android/core` or `Android/app`) |
| [ux-design](.agents/skills/ux-design/SKILL.md) | building or changing anything users see or interact with |
| [usability-review](.agents/skills/usability-review/SKILL.md) | reviewing usability and accessibility, before releases or after larger UI changes |

New skills are added together with the first issue of their area. When a
convention changes, update its skill in the same pull request.

## Validation

- Core: `swift build` and `swift test` in `Core/`.
- App (macOS only): `xcodegen generate --spec App/project.yml`, then build with
  `xcodebuild` as described in the [quality-check skill](.agents/skills/quality-check/SKILL.md).
- Android: `./gradlew --no-daemon :core:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug`
  in `Android/`.
- Spec: every file in `spec/` is valid JSON; progression cases run in the Core
  and Android core tests.
- Never claim that a check passed without running it. Report checks that could
  not run and why (for example app builds without macOS: CI runs them).

## Conventions

- Use English for all repository content: code, comments, documentation,
  commit messages, pull requests and maintainer-authored issues. User-facing
  text is translated through String Catalogs (German and English).
- Keep the project small. Add structure only for a concrete, current need.
- All data stays on the device. Never add analytics, tracking, accounts,
  network calls to own servers or AI service calls. The AI integration is
  export and import through the share sheet and clipboard only.
- Domain logic lives in `Core`, not in views. Views call `Core` and SwiftData;
  they contain no progression or statistics logic.
- Production code obtains the current time only from an injected clock
  (`any Clock<Duration>` or an injected `() -> Date` provider); tests pass fixed
  values.
- Weight suggestions are deterministic and follow `spec/progression/cases.json`.
  A rule change updates the cases, the Core implementation and
  `docs/requirements.md` in the same pull request.
- The export format is versioned. A format change follows the
  [export-format skill](.agents/skills/export-format/SKILL.md).
- SwiftData schema changes only through a new `VersionedSchema` and a migration
  stage. Never change a released schema version.
- Pin new dependencies to an exact version and check that their license is
  compatible with AGPL-3.0. Prefer no dependency.
- Change toolchain major versions (Swift, Xcode, iOS deployment target) only in
  a dedicated pull request.

## Workflow

1. Read the issue, its acceptance criteria, its blocked-by relationships and
   related open pull requests before editing. Do not start an issue whose
   blocking issues are still open unless asked. Never work directly on `main`.
2. Keep each pull request focused on one coherent change. Do not include
   unrelated cleanup.
3. Use an English Conventional Commit pull request title describing the
   complete change; it becomes the squash commit and release-note entry. Use
   `!` or a `BREAKING CHANGE:` footer only intentionally (see
   [releasing](docs/releasing.md)).
4. Update documentation together with the behavior it describes.
5. Merge `main` into a feature branch to update it. Never force-push or rewrite
   published history.
6. Track dependencies between issues only with GitHub's blocked-by
   relationships, not as lists in issue bodies.
7. Agents never merge, approve pull requests, start releases, upload builds or
   change repository settings unless explicitly asked.
8. If CI fails on `main`, fixing or reverting the breaking change comes before
   any other work.

## Workflow security

The repository is public: anyone can open a pull request from a fork, and
workflow logs are public.

- Never use `pull_request_target`, or `workflow_run` with code from a pull
  request. Pull request workflows run with a read-only token and without
  secrets, and must stay that way.
- Never use self-hosted runners.
- Declare minimal `permissions` per workflow and job. Pin third-party actions
  to a full commit SHA with the version in a comment.
- Pass untrusted values (pull request titles, branch names, issue text) to
  scripts through environment variables, never by expanding `${{ }}` inside
  `run` scripts.
- Signing certificates, provisioning profiles and App Store Connect API keys
  are repository or environment secrets, used only by workflows that run on
  `main` or manually by the owner. Never print them and never commit them.

## Public repository

- Write for a public audience: neutral, factual, without references to private
  conversations, sessions or individuals.
- Never commit secrets, credentials, team IDs, personal training data or
  machine-specific paths. Test data is synthetic. Configuration examples use
  placeholders.
- Record decisions in [architecture](docs/architecture.md#decisions) as dated
  entries with their rationale.
