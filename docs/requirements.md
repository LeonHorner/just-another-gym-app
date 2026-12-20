# Requirements

This document describes what version 1.0 of Just Another Gym App does. It is
the reference for issues and acceptance criteria. Decisions behind it are
recorded in [architecture](architecture.md#decisions).

## Scope

- Native iOS app (SwiftUI, SwiftData, Swift Charts), German and English, kg and
  lb.
- All data stays on the device: no account, no server, no analytics.
- Free, without in-app purchases. Distribution through the App Store.

Not in 1.0: a bundled exercise database with animations, social features,
cardio tracking UI, Apple Watch, sync between devices, Android, web.

## Plans and cycle

- A plan consists of training days that rotate in a fixed order (for example
  Push → Legs → Pull), independent of the weekday.
- The home screen shows the next day in the cycle and when it was last
  trained. Any other day can be started instead; the cycle continues after the
  last completed day.
- Each plan exercise has an order, a number of working sets, a repetition range
  (presets 6–10, 8–12, 10–15 or custom), a rest duration and an optional note.
- Exercises can be grouped into supersets.
- Plans are versioned. Every change, manual or from an AI suggestion, creates a
  new version with date and reason; past sessions keep their version.

## Gyms and exercise variants

| Object | Content |
|---|---|
| Gym | Name |
| Exercise | Name, primary and secondary muscle groups, description (movement, focus, common mistakes) |
| Variant | Exercise, zero or more gyms, equipment, weight kind, weight step or list of available weights, machine settings (free text), optional photo, video and external link |

- A plan refers to exercises; a session uses a variant of each exercise.
- History and progression belong to the variant, not to the gym.
- Starting a session optionally selects a gym (preselected: the last one).
  "No gym" offers all variants.
- If a gym has no variant for a plan exercise, the user picks a substitute,
  creates a variant or skips the exercise for this session.
- Weight kinds: absolute weight, added weight on top of body weight, assisted
  (body weight minus assistance), body weight only.
- Metric kinds: weight × repetitions; distance × time (stored, no UI in 1.0).

## Guided training

- Start the next (or any) day, optionally choose a gym, then the app shows one
  exercise at a time: name, set x of y, target repetitions, suggested weight,
  machine settings and the values of the last session of this variant.
- Tapping a set accepts the suggestion; steppers adjust weight and repetitions.
  Extra sets, notes per exercise and an optional RIR value per set are possible.
- Set types: warm-up and working. Warm-up sets can be suggested from the
  working weight for selected exercises (for example 50 % × 10, 75 % × 5).
- Day overview with all open exercises; reorder by drag and drop or choose
  "next" when a machine is taken. The plan itself does not change.
- Supersets alternate A1 → B1 → rest → A2 → B2.
- Rest timer starts after each logged set (after the group in a superset),
  notifies when it ends and shows a Live Activity on the Lock Screen.
- Sessions can be finished, cancelled and edited later; duration is recorded.

## Weight suggestions

Suggestions are computed deterministically from the history of the same
variant. They never change data on their own; a set counts only when the user
logs it. The normative examples are in
[`spec/progression/cases.json`](../spec/progression/cases.json).

1. The working weight is the weight of the first working set. Warm-up sets do
   not count for working weight or progression.
2. All working sets of the last session were done at the working weight and
   reached the upper end of the range → increase the working weight by one
   step (or to the next available weight); target = lower end of the range.
3. Otherwise → same working weight; target per set = last repetitions + 1,
   at most the upper end of the range.
4. Within a session: a set below the lower end of the range → suggest one step
   less for the remaining sets. The next session starts with the previous
   working weight again.
5. Already the first working set below the lower end → the next session starts
   one step lower.
6. Stagnation: three sessions of the same variant without progress (neither
   more repetitions nor more weight) → the variant is flagged and a reset to
   about 90 % of the working weight, rounded to the nearest step or available
   weight, is suggested. It applies only after confirmation.
7. No history → no suggestion; the user enters the starting weight.

## Statistics

| Statistic | Content | Period |
|---|---|---|
| Volume per muscle group | Working sets and tonnage per week; primary counts fully, secondary half | week, 4 and 12 weeks |
| Progress per variant | Top set and estimated 1RM (Epley) | all history |
| Frequency | Sessions per week, days since each training day | 12 weeks |
| Records | Best weight, repetitions at weight, estimated 1RM per variant | all history |
| Stagnation | Variants without progress for n sessions | current |

## Exercise library

- Exercises and variants are user data. An optional starter library provides
  common exercises with original descriptions and muscle groups.
- Own photos and short videos per variant are recorded with the camera or
  picked from the photo library and stored locally. External videos are only
  linked, never copied into the app.

## AI plan suggestions

- "Export for AI" creates a text with instructions, the current plan, the
  progression rules, gyms and variants, and the last 6–8 weeks per exercise as
  compact JSON, shared through the share sheet to any AI assistant, with an
  optional request in the user's words.
- The assistant answers with a plan proposal in a fixed, versioned JSON schema
  with a reason per change.
- Pasting it into the app validates it against the schema and shows a diff
  (old and new per exercise); accepting creates a new plan version.
- The app never calls an AI service and never sends data anywhere itself.

## Data, import and export

- Full JSON export and import (backup), versioned by
  [`spec/export.schema.json`](../spec/export.schema.json), through the Files app
  and the share sheet.
- One-time import of Alpha Progression's CSV export (see below) with a preview.
- Later: write workouts to Apple Health, optional iCloud sync.

### Alpha Progression import

The export consists of three semicolon-separated files with decimal commas.

| File | Structure | Becomes |
|---|---|---|
| Plans | Block per plan (`Name;Date`), lines `Day N · Name` and `N. Exercise · Equipment [· Superset k]`; `x Sätze`; `y Wdh` | archived plan versions with supersets; the repetition target becomes the middle of a range (8 → 6–10, 10 → 8–12, 12 → 10–15, others to the nearest) |
| Workouts | Header `Day · Day N · Week W · Plan`; `Date Time`; `Duration`, per exercise `N. Exercise · Equipment · Target Wdh [· Superset k] [· 1 Dropset]` with an optional note, then `#;KG;WDH` or `#;KM;MIN.` rows | sessions with sets; notes become machine settings of the variant |
| Custom exercises | `NAME;EQUIPMENT;MUSKEL;HILFSMUSKELN;ART;METRIKEN;KÖRPERGEWICHT;NOTIZEN` | exercises with muscle groups; notes become machine settings |

- Weights: number = absolute, `+67,5` = added weight, `-25` = assistance,
  `+0` = body weight only.
- Warm-up sets are not marked in the export. The import proposes a first set
  with clearly less weight than the following sets as warm-up; the user
  confirms in the preview.
- Exercise identity is name + equipment. The preview allows merging variants.
- The export has no gym; imported sessions and variants have no gym and can be
  assigned later. Muscle groups of standard exercises come from the starter
  library.
- Parser details: optional quotes, HTML `<br>` in notes, empty exercise blocks,
  hours without leading zero, durations such as `1:46 Std.`, `59 Min.`,
  `1 Std.`, header lines with and without quotes.
- Test fixtures are synthetic files in the same format, never real exports.

## Distribution

- Regular App Store release as a free app without in-app purchases; TestFlight
  only during development.
- Requires a unique App Store name, a privacy policy (privacy label "Data Not
  Collected") and a declared trader status under the EU Digital Services Act.
