# Agent instructions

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

New skills are added together with the first issue of their area. The skills
`implement-issue`, `testing`, `ux-design` and `usability-review` are shared; edit
only their `PROJECT.md`.

## Validation

- Core: `swift build` and `swift test` in `Core/`.
- App (macOS only): `xcodegen generate --spec App/project.yml`, then build with
  `xcodebuild` as described in the [quality-check skill](.agents/skills/quality-check/SKILL.md).
- Android: `./gradlew --no-daemon spotlessCheck :core:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug`
  in `Android/`.
- Spec: every file in `spec/` is valid JSON; progression cases run in the Core
  and Android core tests.
- Without macOS, CI runs the app builds; say so in the pull request.

## Conventions

- User-facing text is translated through String Catalogs (German and English).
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
- Pin new dependencies to an exact version with a license compatible with
  AGPL-3.0. Prefer no dependency.
- The repository is public, and so are its workflow logs. Never commit team IDs
  or personal training data.
- Signing certificates, provisioning profiles and App Store Connect API keys
  are repository or environment secrets, used only by workflows that run on
  `main` or manually by the owner. Agents never upload builds unless explicitly
  asked.
- Record decisions in [architecture](docs/architecture.md#decisions) as dated
  entries with their rationale. [Releasing](docs/releasing.md) describes how
  pull request titles determine the version.

<!-- gantryline:start (shared rules, overwritten by updates; own rules belong outside) -->

## Shared rules

These rules are the same in every project. Where the project's own rules in this file differ, they win.

### Content

- Use English for all repository content: code, comments, documentation, commits, pull requests and maintainer-authored issues, even when instructions are given in another language. Translate user-facing text the way the project does.
- Write neutrally and factually for readers without context: no references to private conversations, agent sessions or individuals.
- Never commit secrets, credentials, personal or production data, or machine-specific paths. Test data is synthetic, and examples use placeholders.
- Keep the project small. Add structure and dependencies only for a concrete, current need. Pin new dependencies to a version and check their license.
- Record decisions with their date and rationale where the project keeps them.

### Changes

- Read the issue, its acceptance criteria, its blocked-by relationships and related open pull requests before editing. Do not start an issue whose blocking issues are open unless asked. Track such dependencies only with GitHub's blocked-by relationships.
- Ask before choosing when a requirement is ambiguous, contradicts a recorded decision or needs a product choice.
- Never work directly on `main`. Keep a pull request to one coherent change without unrelated cleanup. Upgrade major versions of toolchains and frameworks in a pull request of their own.
- Tests and documentation change together with the behavior they describe. When a convention changes, update its rule or skill in the same pull request.

### Checks

- Never claim that a check passed without running it. Say what could not run and why.
- Never skip, disable or weaken a check, and never repeat it until it is green. Fix the cause or report it.
- If CI fails on `main`, fixing or reverting the cause comes before any other work.

### Git and pull requests

- The pull request title is an English Conventional Commit that describes the complete change. It becomes the squash commit and the release note. Use `!` or a `BREAKING CHANGE:` footer only for a breaking change.
- Update a branch by merging `main` into it. Never force-push, rewrite published history or discard the changes of others.
- Open pull requests and mark finished ones ready for review without asking, even though this starts the automatic checks.
- Merge, start a workflow by hand, release, deploy or change repository settings only when explicitly asked.
- Never submit an approving review. That is up to a person.

### Workflows

- Never use `pull_request_target`, `workflow_run` with code from a pull request, or self-hosted runners. Pull requests from forks get no secrets and only a read-only token.
- Give each workflow and job only the permissions it needs. Pin actions to a full commit SHA with the version in a comment.
- Pass untrusted values such as titles, branch names and issue text to scripts through `env`, never through `${{ }}` inside `run`.
- Never print secrets. Use them only in jobs that run on `main` or are started by a maintainer.

### Agent files

- `AGENTS.md` holds the rules for all agents. `CLAUDE.md` contains only the line `@AGENTS.md`; add no other tool-specific instruction files.
- Skills live in `.agents/skills/`. After adding, renaming or removing one, or changing its `name` or `description`, run `node .agents/sync-skills.mjs`, which writes the pointers in `.claude/skills/`.
- This block and the files marked as shared are maintained in [Gantryline](https://github.com/LeonHorner/gantryline) and overwritten by its updates. Change them there. What only this project needs belongs outside the block, or into the `PROJECT.md` next to a shared skill.

<!-- gantryline:end -->
