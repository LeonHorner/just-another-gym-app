# Architecture

## Overview

```
App (SwiftUI, SwiftData, ActivityKit)
  │  maps stored models to Core values and back
  ▼
GymCore (Swift package, no Apple-only frameworks)
  ├─ Progression   weight suggestions, working weight, stagnation
  ├─ Statistics    volume, records, estimated 1RM, frequency
  ├─ Export        JSON backup, AI exchange format
  └─ Import        Alpha Progression CSV
  ▲
spec/ (platform-neutral contracts)
  ├─ export.schema.json
  └─ progression/cases.json
```

- **GymCore** holds all domain logic as plain Swift values and pure functions.
  It does not know SwiftData, SwiftUI or the file system layout of the app. It
  builds and tests on macOS, Linux and Windows, so most work does not need a
  Mac.
- **App** owns persistence (SwiftData), UI, notifications and the Live
  Activity. It converts its models to GymCore values, calls GymCore and stores
  the results. Views contain no domain logic.
- **spec/** defines contracts that any implementation (iOS today, possibly
  Android or web later) must satisfy. GymCore tests run the progression cases
  and validate exports against the schema version.

## Data model (outline)

Gym · Exercise (muscle groups, description) · Variant (exercise, gyms, equipment,
weight kind, weight step or available weights, settings, media) · Plan →
PlanVersion → TrainingDay → PlanExercise (sets, rep range, rest, superset
group) · Session (plan version, day, optional gym, start, duration) →
SessionExercise (variant) → Set (type, weight, reps or distance and time, RIR,
note).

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
  needed for meaningful suggestions from the first session.
