---
name: ios-feature
description: Structure and conventions for app code in Just Another Gym App - App/project.yml with XcodeGen, SwiftUI views without domain logic, SwiftData models, String Catalog translations, Live Activity and notifications. Use when adding or changing anything in App/.
---

# iOS feature

## Structure

- `App/project.yml` is the source of truth for targets, settings and
  capabilities. Change it instead of Xcode project settings; regenerate with
  `xcodegen generate --spec App/project.yml`. Never commit the `.xcodeproj`.
- `App/Sources/` is grouped by feature (`Training/`, `Plans/`, `Statistics/`,
  `Library/`, `Settings/`), plus `Persistence/` for SwiftData models and
  mapping to `GymCore` values.
- Domain logic lives in `GymCore`. Views and view models call it; they do not
  calculate weights, statistics or parse files themselves.
- Use Swift 6 strict concurrency. UI state is `@MainActor`; long work
  (imports, statistics over all history) runs off the main actor and reports
  progress.

## SwiftUI

- Small views with explicit inputs; `@Observable` view models where a view has
  logic beyond presentation.
- Use system components and SF Symbols before custom ones; follow the Human
  Interface Guidelines and the [ux-design skill](../ux-design/SKILL.md).
- Every view that shows data has an empty, loading and error state.
- Text that is less prominent than the text next to it uses `.secondaryText`,
  not `.secondary`: the system style has a contrast of about 3.4:1 in the light
  appearance, below the 4.5:1 of the ux-design skill.
- Provide previews with synthetic data for every screen. Previews must not
  touch the real store.

## SwiftData

- Models are part of a `VersionedSchema`; follow the
  [data-migration skill](../data-migration/SKILL.md) for every change.
- Inject the `ModelContainer`; tests and previews use an in-memory container.

## Text and localization

- All user-facing text goes through `App/Resources/Localizable.xcstrings`,
  source language English, with German for every string.
- Look texts up with `String(appLocalized:)`, never with `String(localized:)` or
  a plain `Text("…")`: only the shared lookup follows a language change without
  a restart. Format dates with `AppFormatting.formatDate` or `dateLocale`.
  `node tools/app-texts/check-app-texts.mjs` checks this in CI.
- The Live Activity extension cannot read the app's settings. It uses
  `LocalizedText` with the `languageCode` of its content state.
- Texts stored in state (workout title, scheduled notification) do not update on
  their own; refresh them in `RootTabView.applyLanguageChange`.
- Use the domain terms from [`docs/ux/users-and-tasks.md`](../../../docs/ux/users-and-tasks.md)
  (set, rep, superset, warm-up). Format numbers, weights and dates with the
  user's locale; never build strings by concatenating numbers and units.

## Live Activity and notifications

- The rest timer schedules a local notification and updates a Live Activity;
  both are cancelled when the set is logged early or the session ends.
- The rest notification can be turned off or silent (`RestNotificationSettings`);
  schedule it only through `RestTimerController`.
- Request notification permission when the user first starts a rest timer,
  with an explanation; the app works without it.

## Privacy

- No network access, analytics or third-party SDKs. Camera and photo access
  only when the user adds media, with usage descriptions in `project.yml`.
- The privacy manifest declares no data collection; update it with any API
  that requires a reason.
