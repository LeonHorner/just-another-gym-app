# Architecture

## Overview

```
App (SwiftUI, SwiftData, ActivityKit)       Android/app (Compose, Material 3, Foreground Service)
  │  maps stored models to Core values       │  persists versioned JSON via core
  ▼                                          ▼
GymCore (Swift package, no Apple APIs)     Android/core (pure Kotlin JVM module)
  ├─ Progression   weight suggestions, working weight, stagnation
  ├─ Statistics    volume, records, estimated 1RM, frequency
  └─ Export        JSON backup, AI exchange format
  ▲                                          ▲
spec/ (platform-neutral contracts)
  ├─ export.schema.json
  ├─ ai-plan-proposal.schema.json
  ├─ plates/cases.json
  └─ progression/cases.json
```

- **GymCore** holds all domain logic as plain Swift values and pure functions.
  It does not know SwiftData, SwiftUI or the file system layout of the app. It
  builds and tests on macOS, Linux and Windows, so most work does not need a
  Mac.
- **App** owns persistence (SwiftData), UI, notifications and the Live
  Activity. It converts its models to GymCore values, calls GymCore and stores
  the results. Views contain no domain logic.
- **Android/core** is a pure Kotlin JVM port of `GymCore` verified directly
  against `spec/` and shared fixtures for guaranteed iOS ↔ Android backup
  interoperability. **Android/app** provides the native Jetpack Compose /
  Material 3 UI, local versioned JSON storage and Foreground Service timer
  notification.
- **spec/** defines contracts that both iOS and Android (and any future web
  client) must satisfy. Both `GymCore` and `Android/core` test suites run the
  progression cases and validate exports against the schema versions.

## Data model (outline)

Gym (plate sets, plate set per variant) · Exercise (muscle groups, description, optional default rest) · Variant (exercise, gym
availability `allGyms`/`selectedGyms`, gyms, equipment, weight kind, weight
step or available weights, settings, media, optional main image) · Plan → PlanVersion → TrainingDay
→ PlanExercise (sets, rep range, rest, superset group) · Session (optional plan
version and day, optional gym, start, duration) → SessionExercise (variant,
optional session superset group) → Set (type, weight, reps or distance and
time, RIR, note) · PlannedWorkout (name, optional day, gym and note, PlanExercises,
optional completion).

The SwiftData schema is versioned with `VersionedSchema` and a
`SchemaMigrationPlan` from the first release on.

## Decisions

Dated entries; newest last. Each states the decision and its rationale.

- **2026-12-20 — Native iOS with SwiftUI and SwiftData.** Live Activities,
  camera access and a fast, one-handed UI in the gym are simplest natively.
  Android and web are possible later as separate UIs against the same `spec/`.
- **2026-12-20 — Local-first, no account, no server, no analytics.** Training
  data is personal; the app must work offline in the gym. Backup is a manual
  JSON export.
- **2026-12-20 — Domain logic in a platform-neutral Swift package (`Core`).**
  Keeps logic testable without a Mac and on CI Linux runners; views stay thin.
- **2026-12-20 — Deterministic progression defined by test cases.** Weight
  suggestions follow double progression with the rules in
  [requirements](requirements.md#weight-suggestions); `spec/progression/cases.json`
  is normative so that every implementation behaves the same.
- **2026-12-20 — Working weight is the first working set; warm-up is a set
  type.** Real training logs contain lighter first sets; treating them as
  working weight would produce wrong suggestions.
- **2026-12-20 — Progression per variant, gyms optional.** Machines differ
  between gyms; weights are only comparable on the same equipment. A session
  may have no gym; imported history has none.
- **2026-12-20 — AI only through export and import.** No API keys, no network
  calls, works with any assistant. The AI proposes plan changes; the app never
  applies them without confirmation and never computes weights with AI.
- **2026-12-20 — Xcode project generated with XcodeGen.** `App/project.yml` is
  reviewable text without merge conflicts and lets CI on macOS runners build
  the app, so development is possible without a local Mac.
- **2026-12-20 — Public repository under AGPL-3.0; media under CC BY-SA 4.0.**
  Open source with copyleft. Contributors additionally permit App Store
  distribution (see [CONTRIBUTING](../CONTRIBUTING.md)) because App Store terms
  conflict with the AGPL for third-party code.
- **2026-12-20 — App Store release as a free app without in-app purchases.**
  The goal is normal use without TestFlight; free without purchases keeps the
  app simple and outside commercial obligations.
- **2026-12-20 — Alpha Progression CSV import in 1.0.** Existing history is
  needed for meaningful suggestions from the first session. The UI labels the
  action neutrally ("Import CSV history") with factual compatibility notes
  rather than presenting third-party branding as an official integration.
- **2026-12-20 — Five-tab iOS 26 UI with Alpha-Blue accent and selective Liquid
  Glass.** Top-level navigation uses five tabs (`Training`, `Plans`,
  `Statistics`, `Exercises`, `Settings`). The accent color is blue meeting
  WCAG 2.2 AA (`≥ 4.5:1`) in Light and Dark modes, while respecting iOS system
  accessibility settings (`Increase Contrast`, `Reduce Transparency`, `Reduce
  Motion`, Dynamic Type). iOS 26 Liquid Glass is applied only to floating
  navigation and chrome layers (tab bar, `.tabViewBottomAccessory` active
  session mini-bar, toolbar pills, rest timer pill, sheets, Live Activity);
  content surfaces (set rows, cards, charts) stay solid for legibility in the
  gym.
- **2026-12-20 — Tabular workout entry, sequential check-off, opt-in RIR and
  persistent rest-finished bar.** Each exercise uses a compact set table with a
  slide-up numeric/stepper overlay and quick-pick pills. Only the next unlogged
  set can be checked off to prevent mis-taps, completed rows turn green without
  a redundant toast, RIR is hidden by default and enabled in Settings, `+ Warm-up`
  adds one warm-up set per tap with undoable deletion on all sets, the rest
  timer stays visible as "Rest finished" with `+15 s` / `+30 s` extend controls,
  and the finish dialog omits discard once all planned sets are complete.
- **2026-12-20 — Universal (`allGyms`) and multi-gym (`selectedGyms`) variant
  availability with on-the-fly session assignment.** Free-weight and bodyweight
  variants work across all gyms automatically, while identical machines can be
  linked to several gyms sharing one progression history. Distinguishing
  `allGyms` from an empty `selectedGyms` list preserves unassigned CSV-imported
  variants, and adding a new gym requires no upfront mapping because missing
  variants are adopted or created directly inside the active workout.
- **2026-12-20 — Session-level superset splitting/linking and free workouts
  without a plan.** Superset exercises appear as individual, visually linked
  items in the top strip and can be split or linked during a session when
  machines are busy or free without changing the saved plan (recorded via an
  optional `supersetGroup` on `SessionExercise`). Users can also start a free
  workout without a plan (`planVersionId` and `trainingDayId` optional); logged
  sets count toward variant history and statistics without advancing the plan
  cycle.
- **2026-12-21 — Optional machine base weight on variants.** Variants can store
  an optional `baseWeight` (e.g., an assisted dip machine's `35 kg` base
  counterweight, a leg press sled, or a barbell). Users still log the net
  assistance, total load, or added load so progression rules, statistics, and
  Alpha Progression CSV compatibility stay unchanged, while the workout UI
  derives and displays the concrete machine or plate setting (for assisted:
  `baseWeight + assistance`, e.g., `35 + 25 = −60 kg` on the machine; for
  absolute: `max(0, total − baseWeight)` plates to load; for added:
  `baseWeight + added`).
- **2026-12-21 — Unsigned device IPA builds via GitHub Actions for
  sideloading.** `.github/workflows/build-ipa.yml` builds an unsigned `Release`
  `.ipa` on `macos-26` (automatically on `App/` or `Core/` changes to `main`
  and manually via `workflow_dispatch`) without signing secrets, enabling
  personal device installation from Windows, Linux, or macOS prior to
  TestFlight or App Store setup.
- **2026-12-22 — Native Android app with Kotlin, Jetpack Compose, Material 3,
  pure Kotlin core and main-branch APK builds.** Targets 1:1 feature and design
  parity with iOS (`minSdk 29` / `targetSdk 35`, fixed Alpha-Blue accent with
  WCAG 2.2 AA contrast in Light and Dark modes, five bottom tabs, floating
  active-session mini-bar, tabular set entry, swipeable and reorderable
  exercise strip, and an ongoing Foreground Service timer notification
  replacing iOS Live Activity). Native Material 3 tonal/elevated surfaces
  replace iOS 26 Liquid Glass. `Android/core` is a pure Kotlin JVM module
  verified directly against `spec/progression/cases.json` and
  `spec/export.schema.json` (with case-insensitive UUID matching and UTC
  ISO-8601 timestamps) for guaranteed iOS ↔ Android backup interoperability.
  Data is persisted locally as atomic versioned JSON via `BackupCodec` to avoid
  ORM/KSP drift and keep dependencies minimal. `.github/workflows/build-apk.yml`
  builds a sideloadable `.apk` automatically on `main` and on manual dispatch.
- **2026-12-22 — Releases through GitHub with IPA and APK, no app stores for
  now.** The Release workflow attaches both builds under stable file names. The
  IPA stays unsigned because users sign it when sideloading. The APK is signed
  with a permanent release key from the first release on, because Android only
  installs updates signed with the same key. This replaces the App Store release
  planned on 2026-12-20 until further notice.
- **2026-12-22 — Plan cycles are derived, only skipped days are stored.** The
  cycle number and progress are computed from sessions and skipped days instead
  of a stored counter, so edited, deleted or imported sessions never leave it
  inconsistent. A cycle needs every day once; a day left open by training out of
  order is suggested again instead of being dropped, and skipping is the
  explicit way to leave it out. Skipped days are an optional `skippedDays` field
  on plans in the export (format version unchanged).
- **2026-12-22 — `SchemaV2` for skipped days before the first release.** The
  rules allow changing `SchemaV1` until then, but sideloaded builds already hold
  real training data. `SchemaV2` adds one independent model and reuses all
  `SchemaV1` models, so existing stores migrate with a lightweight stage.
- **2026-12-22 — Finishing a workout moves from the toolbar to the overview.**
  Finishing happens once per workout, but its label took space from the title on
  every set. The toolbar keeps only the overview button; the overview offers
  finishing at any time, and the workout screen shows a prominent finish button
  once no working set is open. The exercise name uses the full card width, and
  linking a superset is an icon next to the exercise actions.
- **2026-12-22 — Standard exercises ship with the app instead of an optional
  starter library.** `spec/standard-exercises.json` is the single source for both
  platforms. Fixed ids let backups and updates recognize the exercises. The
  exercises are copied into the user's data once; setup and execution texts are
  only looked up, so they follow the app language, can be corrected in an update
  and need no change to the stored schema or the export format. Because every
  device now holds these exercises before a restore, an import replaces the ones
  the user never touched.
- **2026-12-22 — Android draws full-screen content in the activity window.**
  Full-screen dialogs are separate windows. Some devices place them below the
  status bar with the height of the whole screen, which cut off the rest timer
  and the finish button at the bottom. `FullScreenHost` now draws these screens
  above the tabs in the same window and handles the system back gesture. Only
  small dialogs and bottom sheets still use their own windows. The active
  workout has one main button at the bottom, as on iOS: check off the next set,
  enter a missing weight or finish the workout.
- **2026-12-23 — Only changed instruction texts are stored.** `setup` and
  `execution` are optional fields of a variant in the export (format version
  unchanged). An absent, empty or unchanged text means the standard text, so it
  still follows the app language and later corrections. On iOS, `SchemaV3` adds
  an independent model for these texts and reuses all earlier models, so
  existing stores migrate with a lightweight stage.
- **2026-12-23 — The Android workout notification is a Live Update.** Android 16
  promotes ongoing notifications to the lock screen and a status bar chip, the
  closest counterpart to the Live Activity. The existing foreground service
  notification requests promotion instead of a second notification. Android does
  not promote colorized notifications, so the solid background remains only where
  Live Updates are unavailable, turned off or dismissed. The API needs
  `compileSdk 36`; `targetSdk` stays 35, so the app's behavior is otherwise
  unchanged. The system decides whether to promote: the first Android 16 release
  does not yet, and manufacturers may add their own conditions. The channel has
  default importance without sound or vibration, because Android can hide
  silent channels on the lock screen.
- **2026-12-23 — The duration of a plan is counted in cycles.** Cycles already
  describe progress independent of the calendar, so breaks do not use up the
  duration. It belongs to the plan and not to a version, because extending a plan
  does not change its training days. Exports carry it as the optional
  `durationCycles` field (format version unchanged). `SchemaV4` stores it in one
  independent model, so existing stores migrate with a lightweight stage.
- **2026-12-23 — Supersets are created by linking neighbors and numbered by
  position.** Choosing "Superset 1–4" per exercise exposed the stored group
  number, and that number was also shown as the position, so a superset in the
  middle of a workout started again at 1. `supersetGroup` now only identifies
  which exercises belong together; labels are derived from the order. Linked
  exercises are kept next to each other. The stored data and the export format
  are unchanged.
- **2026-12-23 — Weights are stored in kilograms and shown in the unit of the
  gym.** The unit used to be a global label, so switching it changed the meaning
  of every stored number. A unit per set would need conversions in every rule and
  statistic. Now all stored weights are kilograms in full precision, and a weight
  entered in pounds is stored as its exact equivalent, so switching back and forth
  never changes data. Progression rules run on numbers in the unit of the gym:
  steps map 2.5 kg to 5 lb instead of 5.51 lb, and weights from the other unit
  count as the nearest loadable weight. Exports always contain kilograms, with
  the optional `defaultWeightUnit` and `weightUnit` of a gym (format version
  unchanged). `SchemaV5` stores the unit of a gym in one independent model; its
  custom migration stage converts the numbers of stores that were used in pounds
  and leaves stores in kilograms untouched.
- **2026-12-23 — One app icon for iOS and Android.** A tilted dumbbell in two
  blues. The iOS asset catalog has a light, a dark and a tinted variant; Android
  uses the dark one. All of them and the Android launcher vectors share the same
  geometry, so a change to one is made in all. Themed and notification icons
  use a one-color version of the same mark. The dark iOS variant keeps its own
  dark blue background instead of the system's, to match Android. The light one
  is turquoise and uses darker blues, so the mark stays readable when small.
- **2026-12-23 — No CSV import.** Supersedes the 2026-12-20 entry on the Alpha
  Progression CSV import. The CSV files contain no gyms and do not mark warm-up
  sets, so imported history needs manual follow-up. The JSON backup is the only
  import of training history; data from other apps can be converted to
  `spec/export.schema.json` outside the app.
- **2026-12-23 — Standard exercises follow the app language in the stored data.**
  Names and descriptions are user data, so search, plans and exports read them
  directly. When the language changes, the app rewrites the ones that still
  equal the catalog text of the other language. No marker for changed exercises
  is stored, so this also works for existing libraries and imported backups. An
  import ignores differences that are only the language of the standard text.
- **2026-12-23 — Plate sets and their assignments belong to the gym.** Which
  plates exist depends on the gym, also for variants that are shared between
  gyms, so a variant only stores whether plates go on both sides or in one place.
  The calculator searches all reachable sums instead of only taking the largest
  plate that fits, because that misses exact combinations, for example 2 × 20
  with plates of 25 and 20. It never changes a suggested weight. The export has
  new optional fields (format version unchanged). `SchemaV6` stores everything in
  independent models, so existing stores migrate with a lightweight stage.
- **2026-12-23 — `main` reuses the result of the merged pull request.** Building
  and testing the same files twice delays releases without finding anything new.
  Pull requests record the parent commit and file tree they tested as the name of
  an artifact, and `main` skips its platform jobs only if both match. After the
  merge of an outdated pull request, `main` runs them.
- **2026-12-24 — Body weights are a separate log.** Sets keep storing only the
  added or assisting weight, so a changed body weight never rewrites history,
  suggestions or records; the total load is only displayed. The export has the
  optional field `bodyWeights` (format version unchanged), and `SchemaV7` adds an
  independent model, so existing stores migrate with a lightweight stage.
- **2026-12-24 — Workout energy is a labelled estimate.** The core derives active
  kilocalories only from duration and body weight, with 3.5 MET for resistance
  training from the Compendium of Physical Activities minus 1 MET at rest. There
  is no measurement, so without a body weight there is no number. The weight
  measured closest to the end of the workout counts, so logging one afterwards
  replaces an outdated one.
- **2026-12-24 — Health data is written from an outbox after saving.** The store
  reports changes by the user, and `HealthOutbox` in the core remembers what is
  still to be written or deleted. A workout is therefore saved the same way with
  and without Apple Health or Health Connect. Records carry ids derived from the
  app's own ids. Only things saved after the opt-in are written, because a bulk
  export is hard to undo. Missing records never delete an entry, because Apple
  Health returns nothing when reading is not allowed. The state is a device
  setting and not part of the backup.
- **2026-12-24 — Apple Health asks for both directions of the body weight at once.**
  In the iOS 26 simulator, asking only for reading withdrew an earlier permission
  to write the same type. Both switches therefore request both, and each one still
  decides alone what the app does.
- **2026-12-24 — Body weight can be turned off as a whole.** The switch is a device
  setting that hides the entries instead of removing them; deleting is a separate
  answer. Records in the health store are only deleted on request, also when
  writing is turned off by then, so the outbox still works off open deletions.
- **2026-12-24 — The app states what is not in a backup and does not remind.** A
  reminder that comes back is a repeated prompt, which the ux-design skill rules
  out. The settings therefore show next to the export how many workouts ended
  after the last backup, and no banner, badge or dialog asks for one.
- **2026-12-24 — The outbox never forgets what is in the health store.** Every switch
  offers to delete its own records, and the switch for the body weight asks again
  after records were kept. The ids therefore stay known when a switch is turned off
  or all data in the app is deleted. Calories belong to their workout, so removing
  them means writing the workout again without them.
- **2026-12-24 — iOS keeps running when its store cannot be opened.** The app
  stopped at launch in that case, which left deleting the app, and with it the
  data, as the only way out. The launch now reports the failure and the app shows
  a recovery screen instead of its tabs. Starting empty renames the store files
  instead of deleting them, because a later version may be able to read them. The
  draft of a running workout is renamed with them, and the standard exercises are
  offered again.
- **2026-12-24 — The IPA names its HealthKit entitlement in an ad-hoc signature.**
  A sideloading tool signs the app again and decides which entitlements it
  requests. Without HealthKit the switches stay off and the settings explain it.
- **2026-12-24 — Gradle, the Android Gradle plugin and Kotlin are updated together.**
  Each needs a minimum version of the others, so single updates fail to build.
  Android Gradle plugin 9 compiles Kotlin itself, so the separate Kotlin Android
  plugin is gone. The updated AndroidX libraries need `compileSdk 37`;
  `targetSdk` stays 35, so the app's behavior is unchanged. The Compose BOM
  follows the Compose version these libraries bring in, so that all parts of
  Compose match.
- **2026-12-24 — Photos and videos are backed up in a ZIP archive next to the JSON
  backup.** Media inside the JSON would be a third larger and would have to fit
  into memory. The archive stores its files without compression, because photos
  and videos are already compressed; that keeps the iOS implementation small
  enough to need no dependency. The plain JSON backup stays the default. ZIP64 is
  left out, so an archive is limited to 4 GB.
- **2026-12-24 — Android never saves over data it could not read.** After a failed
  load the state is empty, and every change saved that empty state over the stored
  data. The store now refuses to save until the data was read, and the app shows a
  recovery screen instead of its tabs. Starting empty moves the unreadable file
  aside instead of deleting it, because a later version may be able to read it.
- **2026-12-25 — A stagnation reset is always lighter.** Rounding 90 % to the
  nearest step returned the working weight itself for light loads, for example
  7.5 kg with steps of 2.5 kg. The reset now goes at least one step lower, and
  none is suggested if there is no lighter load.
- **2026-12-25 — The arrangement of the last workouts is kept on the device.** A
  saved workout says neither which plan position an exercise comes from nor which
  sets were left open, so it cannot be compared with its plan. The app keeps this
  for the last 20 workouts next to its settings. It is only needed for a short
  time and can be lost without harm, so it is part of neither the database schema
  nor the backup. An edited workout loses it, because it would no longer match.
- **2026-12-26 — Weight suggestions can be turned off.** Some users plan their
  weights themselves. Sets then start with the values of the last session, taken by
  `ProgressionEngine.repeatLastSession` in both cores. The progression rules and
  their cases are unchanged, because the setting only decides whether they are
  asked. It is stored on the device next to the other settings of the app, on iOS in
  `UserDefaults`, so it needs no new database schema, and it is not part of the
  backup.
- **2026-12-26 — Long breaks add no workout energy.** The estimate counts the
  duration of the workout up to four minutes per logged set. The limit applies to
  the whole workout, because single breaks are not stored, so a long break and
  short ones balance out. Warm-up sets count, because they take time as well. The
  summary and the health store use the same function. Workouts that were already
  written to the health store keep their value until they are changed.
- **2026-12-26 — The history of a variant is kept per training day.** The exercises
  done before change what is possible, so values of another day mislead. Previous
  values, suggestions and stagnation share `workingSetHistory` in both cores, so they
  cannot contradict each other. An increase therefore counts only for its day. Days
  keep their id across plan versions; a day without history falls back to all
  sessions. The statistics judge the days of the active plan, or the day of the last
  session if the variant is on none of them, so old plans raise no warnings.
- **2026-12-26 — A variant of another gym is assigned when the workout is saved.**
  Assigning it as soon as it is chosen left a wrong assignment behind after a
  mistake, even if the user switched back or discarded the workout. The saved
  workout decides instead: only variants with logged sets become available in its
  gym. Nothing has to be undone, and the draft of the workout needs no new field.
- **2026-12-26 — Planned warm-up sets are only a number.** Weight and repetitions
  are derived when the workout starts, by the same function as for `+ Warm-up`, so
  they always fit the working weight. The export gets the optional field
  `warmUpSets` (format version unchanged). `SchemaV8` stores it in one independent
  model per plan exercise with warm-up sets, so existing stores migrate with a
  lightweight stage. A plan proposal of an AI assistant cannot state the number, so
  applying one keeps it for every exercise that was in the plan before. A running
  workout marks the planned sets, so that a change of the variant or the exercise
  brings back exactly those that are still open.
- **2026-12-26 — Stagnation close to the upper end lowers the repetitions first.**
  Someone who repeats 15, 15, 13 in the range 10–15 is nearly ready for more weight,
  so a lighter weight would throw them back too far. The reset takes two repetitions
  off every set, and only one in narrow ranges, where two would leave the range.
  It is offered once per weight, so an exercise cannot stay at one weight forever. A
  repetition reset is recognized from the logged sets instead of being stored, which
  needs no new database schema and also works for sessions logged before. The
  statistics take the range from the active plan; without one they show the weight
  reset.
- **2026-12-26 — Suggestions take breaks into account.** Strength is largely kept for
  about three weeks without training and declines afterwards, so an increase right
  after a break is too much and a lighter start is only useful later. The limits are
  estimates. Two weeks exactly are no break, because a plan with four days and two
  workouts per week repeats every day after 14 days and would otherwise never
  progress. The time since the primary muscles were trained decides about the lighter
  weight, so changing the plan or replacing an exercise does not lower it. Weights are
  not converted between exercises, because that would be a guess. `trainingBreak` in
  both cores works out the days, and the engine stays free of dates.
- **2026-12-27 — The muscle figure is an own drawing shared by both apps.**
  `spec/muscle-map.json` holds the outlines as SVG paths by muscle group, so iOS and
  Android show the same figure and no image library or third-party artwork is needed.
  `tools/muscle-map/draw.py` draws it from a few control points; the apps only read
  the result.
- **2026-12-27 — The history of an exercise is calculated, not stored.**
  `exerciseHistory` in both cores lists the workouts of the chosen variants and marks
  the best set of each. It covers all training days, unlike `workingSetHistory`, which
  is the basis of suggestions. Nothing is added to the database or the export format.
- **2026-12-27 — A machine is a named variant, not an object of its own.** Variants
  already belong to several gyms and carry the history, so a name is all that is
  missing to recognize one machine in two gyms. A separate object would need every
  workout to refer to it as well. The export gets the optional field `name` of a
  variant (format version unchanged). `SchemaV9` stores it in one independent model
  per named variant, so existing stores migrate with a lightweight stage.
- **2026-12-27 — Duplicate variants are combined by rewriting the logged sessions.**
  Workouts refer to the variant by its id, so a link between two variants would have to
  be followed by history, suggestions, statistics and export alike. `mergingVariants`
  in both cores instead returns the data with one variant, and the stores save it in
  one step. Nobody can tell from the data whether two machines are the same, so the
  app never combines them on its own. Importing an older backup adds the removed
  variants again, but without their workouts, because existing workouts stay.
- **2026-12-27 — Gyms are marked inactive instead of being archived or removed.**
  Deleting a gym removes it from its machines and leaves its workouts without a name.
  A flag keeps both and only hides the gym before a workout. The export gets the
  optional field `isInactive` of a gym (format version unchanged). `SchemaV10` stores it
  in one independent model per inactive gym, so existing stores migrate with a
  lightweight stage.
- **2026-12-27 — The app compiles against Android API 37.1.** Compose 1.13 requires
  it. This only makes newer interfaces available to the code; `targetSdk` stays 35
  and `minSdk` 29, so the behavior of Android and the supported devices are
  unchanged.
- **2026-12-28 — Photos and videos are shown with the players of the systems.** iOS
  uses the player of AVKit and Android the `VideoView` of the platform with controls
  of its own, so neither needs a dependency. On Android the camera app records and
  hands over a file, which needs no camera permission but separate entries for a
  photo and a video.
- **2026-12-28 — Sets with different weights are compared by their estimated 10RM.**
  After an increase, the lower end of the range was often a clearly weaker set than
  the last one. The cores now convert repetitions to another weight with the Epley
  formula that the statistics already use, and the display and rule 2 share this
  conversion. The result is rounded to whole repetitions, because a difference below one
  repetition says nothing about progress. Added weight and assistance are left out,
  because the whole load is unknown without the body weight. The choice of the column
  is a setting of the app outside of the SwiftData schema and the export; the
  former RIR switch is only read as its initial value.
- **2026-12-28 — Choices about the suggestions are passed to the engine as options.**
  Users train with different approaches, for example with sets that get heavier on
  purpose. `ProgressionOptions` holds these choices, starting with the heavier start of
  rule 9, and the spec cases name them. Every option has a default, so callers and cases
  without one keep their behavior. They are settings of the app outside of the SwiftData
  schema and the export.
- **2026-12-29 — A set that was lighter keeps its own weight.** The next session put
  every set back to the weight of the first one, but with the repetitions of the
  lighter set, which asked for a jump that nobody had shown. `targetWeights` now states
  the weight per set where it differs. Rule 2 needs all sets at the working weight, so a
  set that stayed lighter would block every increase. At the upper end of the range it
  therefore moves up one step until it has caught up. More weight in a later set counts
  as progress, otherwise catching up would look like stagnation. Sets that were heavier
  than the first still return to the working weight, because rule 9 and its option decide
  about them.
- **2026-12-29 — Targets never lie below the repetition range.** A lighter weight is
  suggested so that the range can be reached again. The floor applies to every target,
  also to open and added sets of a running workout. Added sets no longer copy the
  repetitions of a set that missed the range. Without suggestions they still do.
- **2026-12-29 — The end of a rest is the stale date of the Live Activity.** iOS suspends
  the app during a rest, so it cannot update the Live Activity at `0:00`, and a push
  would need a server. The system redraws a Live Activity on its own only when its
  content becomes stale. The stale date is therefore the end of the rest, and the
  extension shows a stale rest as finished. The system decides when it redraws: in the
  iOS Simulator it did so within seconds after a rest of 150 seconds, but never earlier than
  about two minutes after the last update, so a shorter rest stays green for longer.
  The notification still marks the exact end.
- **2026-12-29 — The Live Activity intents state that they need no authentication.**
  `alwaysAllowed` is the documented default, but on a locked iPhone the buttons asked for
  Face ID. The build marks in the metadata of an intent whether its policy is
  explicit, so all intents of the Live Activity set it. They only change the running workout.
- **2026-12-29 — The sounds of the rest notification are generated or chosen by the user.**
  `tools/rest-sounds/make-sounds.py` computes the sounds for both apps, so there are no recordings with a license of their own. The sounds are ordinary
  notification sounds and do not stop music. Android fixes the sound of a notification
  channel when it is created, so every sound has a channel of its own, created with its
  first alert. iOS accepts only a few audio formats below 30 seconds, so it gets a
  converted copy of an own file in `Library/Sounds`; Android gets an unchanged copy and
  ends the alert after 30 seconds. The choice is a setting of the app outside of the SwiftData schema and the
  export, because it belongs to the device.
- **2026-12-29 — Plan versions are compared when they are shown.** Versions are
  immutable, so their differences need no stored data and no migration, and versions
  from backups have them as well. Days are matched by their id and, because an
  applied AI proposal has new ids, then by their name. A removed and an added
  exercise count as a replacement only when there is exactly one of each at the same
  place; otherwise the pairing would be a guess. The AI preview keeps its own
  comparison, because a proposal names exercises that may not exist yet.
- **2026-12-31 — A plan entry without a rest follows its exercise.** The missing
  `restSeconds` of a plan entry already meant the 90 seconds of the app, so it now means
  the default of the exercise, without a new field or format version. The default is
  the optional field `defaultRestSeconds` of an exercise in exports. `SchemaV11` stores
  it in a model of its own, because a new property would change the `SchemaV1` models.
  Existing entries keep their rest as an own one: the editor always wrote 90 seconds,
  so an intended value cannot be told from an untouched one. `RestDuration` in both cores
  decides which rest applies. A workout reads it when an exercise is added, and a later
  change of the default does not affect it. Updating the plan after a workout never takes over a
  rest from the workout.
- **2027-01-01 — The main image of a variant is stored next to its media.** The choice
  refers to a file on the device, so it belongs to the media and neither to the variant
  in the core nor to the JSON backup. `SchemaV12` stores it in a model of its own, and a
  ZIP backup marks the file with the optional field `mainImage` in `media.json` (format
  version unchanged). The section is a zoom and a center as shares of the photo and
  not a cropped copy: it can be changed at any time, the whole photo stays available, and
  one choice fits the square tile as well as the wide banner. `ImageCrop` in both cores
  calculates the visible part. An import never replaces a main image on the device, and
  combined variants keep the one of the kept variant or otherwise take the next.
- **2027-01-01 — The statistics lead from the plan to single exercises.** The former page
  started with one chart whose variant had to be picked from a long list, and did not say which
  exercises need attention. `StatisticsEngine.exerciseOverview` in both cores now chooses the
  listed exercises, so that the apps only display them. Progress and records moved to a page
  per variant, because numbers of different variants are not comparable. Pins are a setting of the
  app outside of the SwiftData schema and the export: they only arrange a page, are quickly set again, and
  need no migration or format change. Hiding and reordering the sections is left out until there
  is a need for it.
- **2027-01-02 — A planned single workout is an object of its own.** A plan with one day or a
  session without sets would have needed exceptions wherever plans are listed, cycles are counted
  or history is read. `PlannedWorkout` in both cores reuses `PlanExercise`, and its session has
  neither a plan version nor a day, so cycles, suggestions and statistics treat it like a free
  workout without a special case. The date is a calendar day without a time zone, so that it does
  not move while traveling. The session stores the name instead of a reference, because the planned workout can be
  renamed or deleted. `SchemaV13` adds the model and the optional name of a session in a lightweight
  stage. The export gains both as optional fields and keeps its format version: older files stay
  valid, and older app versions ignore them. There are no reminders, because the date is a plan and not an
  appointment.
- **2027-01-02 — Android writes all stored data before it replaces any.** The training
  data and the additional data of the app are two files. They used to be stored one after
  the other, so the first could contain a change that the app reported as failed because of
  the second. Now both are written and synced as temporary files first, which is the step
  that fails when the storage is full, and the training data is replaced last. A file is never written in
  place, because an interruption would damage the only copy. One file for both would rule out
  the remaining gap between the two renames, but the training data is exactly a backup file and
  would need a migration.
