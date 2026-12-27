---
name: android-feature
description: Structure and conventions for Android app and Kotlin core code in Just Another Gym App - Gradle multi-module setup (Android/core and Android/app), Jetpack Compose with Material 3 and fixed Alpha-Blue palette, no domain logic in Composables, injected clocks, EN/DE strings.xml, pinned AGPL-compatible dependencies, and local verification. Use when adding or changing anything in Android/.
---

# Android Feature

## Structure

- `Android/core/`: Pure Kotlin JVM module (`at.leonhorner.justanothergymapp.core`). No Android framework imports. Mirrors `Core/Sources/GymCore/` 1:1 against `spec/progression/cases.json`, `spec/export.schema.json`, and `spec/ai-plan-proposal.schema.json`.
- `Android/app/`: Native Android app (`at.leonhorner.justanothergymapp`), Jetpack Compose + Material 3, `minSdk 29`, `compileSdk 37.1`, `targetSdk 35`.
- Domain logic (progression, statistics, JSON backup, AI exchange) lives in `Android/core`, never inside Composables.

## Design & UI Parity

- Keep 1:1 feature and visual parity with the iOS app: five bottom tabs (`Training`, `Plans`, `Statistics`, `Exercises`, `Settings`), fixed Alpha-Blue accent (`#0057D9` light / `#4DA3FF` dark) meeting WCAG 2.2 AA (`≥ 4.5:1`), solid green completed rows and amber stagnation banners.
- Replace iOS Liquid Glass exclusively with native Material 3 tonal/elevated surfaces (`NavigationBar`, elevated floating active-workout mini-bar, modal bottom sheets, Material 3 `Surface` pills). Do not enable wallpaper dynamic color so the brand accent matches iOS.
- Respect Android accessibility: system font scaling, TalkBack content descriptions, `48dp` minimum touch targets, Light/Dark/System themes.
- Build full-screen content with `GymFullScreenSheet` (or `GymFullScreen`), never with a full-screen `Dialog`: dialog windows are cut off at the bottom on some devices. Use the shared rows, cards and icon badges in `ui/components/` before adding new ones.
- Every list and dialog needs an empty state that says why it is empty and what to do next.
- Set every color role in `Theme.kt`; Material 3 fills missing roles with purple.
- Use `GymOutlinedButton` and `GymFilterChip` instead of the Material 3 originals, whose default borders have too little contrast.
- Replace iOS Live Activity with an ongoing Foreground Service notification containing countdown/status and direct action buttons. On Android 16 and later it is a Live Update: never give it a custom view or a colorized background while it requests promotion.

## Conventions

- Inject clocks (`() -> Instant`) into stores, view models, and domain helpers; tests pass fixed instants.
- No network calls, accounts, analytics, or `INTERNET` permission in `AndroidManifest.xml`.
- All user-facing strings go in `Android/app/src/main/res/values/strings.xml` (English) and `values-de/strings.xml` (German).
- Support iOS ↔ Android backup interoperability: UUIDs serialize with `UuidSerializer` (case-insensitive matching) and timestamps use UTC ISO-8601.
- Pin every Gradle plugin and library dependency to an exact version compatible with AGPL-3.0 (prefer Apache-2.0 / MIT / EPL-2.0).

## Validation

Run from `Android/`:

```sh
./gradlew --no-daemon spotlessCheck :core:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
```

Every change to `Android/core` must pass `ProgressionSpecTests` against `spec/progression/cases.json` and `SpecAndBackupTests` against `spec/` and `Core/Tests/GymCoreTests/Fixtures/`.
