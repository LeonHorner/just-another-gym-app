# Requirements

This document describes what version 1.0 of Just Another Gym App does. It is
the reference for issues and acceptance criteria. Decisions behind it are
recorded in [architecture](architecture.md#decisions).

## Scope

- Native iOS app (SwiftUI, SwiftData, Swift Charts) and native Android app
  (Kotlin, Jetpack Compose), German and English, kg and lb.
- All data stays on the device: no account, no server, no analytics.
- Free, without in-app purchases. Distribution as IPA and APK through
  GitHub Releases, not through app stores for now.

Not in 1.0: a bundled exercise database with animations, social features,
cardio tracking UI, Apple Watch, sync between devices, web.

## Plans and cycle

- A plan consists of training days that rotate in a fixed order (for example
  Push → Legs → Pull), independent of the weekday.
- The home screen shows the next day in the cycle and when it was last
  trained. Any other day can be started instead; the plan continues with the
  first open day after the last completed one.
- One **cycle** (German: *Trainingszyklus*) is complete once every training day
  was trained or skipped, regardless of weekdays, calendar weeks and order.
  Repeating a day does not advance the cycle. Plans and the home screen show the
  number of the current cycle and how many of its days are done.
- The next day can be skipped for the current cycle. Skipping logs no session
  and does not affect history, statistics or weight suggestions. A skip can be
  undone until the next session, and a skipped day can still be trained in the
  same cycle.
- Days that are trained or skipped in the current cycle are marked with an icon
  and text wherever a day can be started. Starting a trained day again first says
  that it does not advance the cycle; starting a skipped day says that it makes
  the day up. Both can be started with one more tap.
- A plan can have a **duration** (German: *Laufzeit*) in cycles; without one it
  runs until the user switches plans. With a duration, plans and the home screen
  show "Cycle 3 of 8". Once all planned cycles are complete, a short note says
  so; nothing is blocked and the plan can be continued.
- One plan is active; the home screen offers its days and the plans tab shows
  it. With more than one plan, the arrows in its card switch directly to another
  one. "All plans" lists every plan with the active one marked. Each plan has its
  own page to view, edit and delete it without activating it; there, only "Use as
  active plan" switches. A newly created plan becomes active.
- A plan and its editor list the training days with their number of exercises and
  working sets. Tapping a day shows its exercises below it, and several days can
  be open at the same time to compare them. At first only the day that matters now
  is open: the one of the running workout, otherwise the next one of the active
  plan. The editor starts with closed days and shows the settings of an exercise
  once it is tapped. A plan with a single day starts with it open.
- During a workout its day is marked "In progress" (German: *Läuft gerade*)
  instead of "Next".
- Editing a plan keeps its cycle, because unchanged days keep their identity.
- Each plan exercise has an order, a number of warm-up sets (0 by default) and
  working sets, a repetition range (presets 6–10, 8–12, 10–15 or custom), a rest
  duration and an optional note.
- The rest of a plan exercise is either the **default** of its exercise, shown with
  its value, or an own one. New entries use the default. The default rest is set on
  the exercise and is 90 seconds if it is unset. Changing it changes every plan entry
  that uses it, but no own rest.
- Exercises can be grouped into supersets by linking an exercise with the next
  one in the plan editor. Moving always takes only one exercise. Another
  exercise between linked ones dissolves the link there and does not join the
  superset; two or more that are still neighbors stay linked. A superset takes one number in the order of the day, its exercises
  get letters: 1, 2, 3A, 3B, 4.
- Plans are versioned. Every change, manual or from an AI suggestion, creates a
  new version with date and reason; past sessions keep their version. Saving
  without a change or with only a new duration keeps the current version.
- A plan and each open day have a row with a small muscle figure. It opens the
  **muscle overview** with the figure from both sides and the planned working sets
  per muscle group, for the whole plan or one day; primary muscles count fully,
  secondary half, warm-up sets not at all. For the whole plan it also shows how many
  groups of the fixed list are trained and names the others. The row is missing when
  no exercise has a muscle group. The plan editor has the same rows and shows the
  muscles of the unsaved plan.
- The version history is in the menu of a plan. Each version lists what changed
  since the one before: added, removed, renamed and moved days, added, removed,
  replaced and moved exercises, and the old and new value of sets, warm-up sets,
  repetitions, rest, notes and supersets. Exercises that only shifted because of
  another change are not listed.
- After a workout that changed its plan day, the completion summary offers to
  **update the plan**. It compares added, removed and substituted exercises, the
  order, the number of working sets and supersets; warm-ups, weights, repetitions
  and RIR do not count, and neither do exercises or sets that were left out. A
  confirmation lists the changes; confirming takes over all of them as a new
  version of the plan, cancelling leaves the plan as it is. The planned number of
  warm-up sets stays, also for a substitute; an added exercise starts with none.
  Nothing is offered for free workouts or when the day was edited during the
  workout. The details of the last 20 workouts offer the same, so that the update
  can be made up for later. Editing the workout or a change of the day ends the
  offer.

## Planned single workouts

- A single workout can be **planned in advance** without belonging to a plan, for
  example for a hotel gym or a makeup workout. It works with and without an active plan.
- It has a name, an optional date without a time, an optional gym, an optional note
  and the same exercise entries as a plan day: sets, warm-up sets, repetition range,
  rest, note and supersets. Only the name is required.
- The plans tab has two parts, "Training plan" and "Single workouts" (German:
  *Trainingsplan* and *Einzelne*). The second one lists the workouts with a date,
  without a date and the completed ones. There they are created, and their pages
  offer to edit, duplicate and delete them.
- While something is planned, the home screen has a "Planned" section (German:
  *Geplant*) below the card of the plan with up to three workouts: today's and
  upcoming ones first, then those without a date, then passed ones. A plus next to
  the title plans another one. Without an open planned workout the section is missing.
- The training calendar marks the date of an open planned workout with a hollow
  square, so that it differs from a logged workout by its shape and not only by its
  color. The selected day lists it, and a workout can be planned for today and later
  days there.
- A planned workout can be started from the home screen, the calendar, the plans tab
  and its page, on any day. It starts in its own gym, otherwise in the one used last.
  The workout is guided like any other and feeds history, weight suggestions and
  statistics, but it never changes the cycle of a plan, just like a free workout.
- Finishing the workout marks the planned one as completed. Its session keeps the
  name, also after the planned workout was renamed or deleted. Discarding the workout
  leaves it open.
- A date that has passed has no consequence and no warning. The workout can still be
  started, rescheduled or deleted.
- Duplicating or planning a completed workout again opens the editor with a copy
  without a date. Deleting asks first and never removes logged workouts.

## Gyms and exercise variants

| Object | Content |
|---|---|
| Gym | Name, optional weight unit, optional plate sets, active or inactive |
| Exercise | Name, primary and secondary muscle groups, description (movement, focus, common mistakes) |
| Variant | Exercise, gym availability (`allGyms` or `selectedGyms`), zero or more gyms, equipment, optional name, weight kind, either a weight step or a list of fixed weights, machine settings (free text), optional own setup and execution text, optional plate calculator, optional photos with a main image, videos and external link |

- A plan refers to exercises; a session uses a variant of each exercise.
- History and progression belong to the variant, not to the gym.
- A variant can have a **name**, for example the brand of the machine. The app then
  shows the name instead of the equipment, and the equipment next to it where
  variants are chosen or described. Variants that are called the same are told
  apart by their gyms. Standard instructions follow the equipment, not the name.
- A new variant can take over the equipment and the weights of another variant of
  the exercise. Name, gyms, machine settings and media are not copied, because
  they belong to the single machine.
- The page of a gym has a checklist of all `selectedGyms` variants, where several
  machines are assigned or removed at once. Machines with a gym or a name come
  first; each row names the other gyms that have it.
- After adding a gym in the settings, the checklist opens so that its machines can be
  chosen right away.
- **Duplicate machines** of an exercise can be combined on request, never
  automatically. The user marks variants with the same weight kind, may enter a
  name and chooses whose weight steps, base weight and plates stay; the one trained
  last is suggested. The remaining variant gets all logged sets, gyms, plate set
  choices and media. Different machine settings are kept line by line, other texts
  only where the remaining variant has none. This cannot be undone and asks for
  confirmation first. It is not offered during a workout, whose exercises refer to
  the variants.
- Equipment is selected from common types (including none / body weight) or from
  custom types, which become selectable for all variants once added. Adding a
  type is offered among the custom types.
- The active workout, its overview, the mini-bar and the Live Activity show the
  used variant next to the exercise name.
- Deleting a plan, exercise, variant or gym asks for confirmation.
- Closing an editor (plan, exercise, variant, logged workout, body weight on
  Android) with unsaved changes asks whether to discard them. Attachments are only deleted once the
  edit is saved or discarded.
- Muscle groups are selected from a fixed list. Imported groups stay selectable.
- The exercise search also finds muscle groups in the app language. Exercise and
  variant searches ignore case, accents and hyphens: "sit ups" and "situps" both
  find "Sit-ups". When adding an exercise to a plan or workout, an unknown name
  can be created directly.
- Every list for choosing an exercise and the exercise library can be filtered by
  primary muscle, equipment and the current gym (the gym of the running workout,
  otherwise the last selected one). Several values can be chosen per filter: one
  of the chosen muscles, and one variant with one of the chosen types of equipment
  that is available in the gym. Filters and text apply together. Active filters
  are visible and removed with one tap, also when nothing matches.
- Substituting an exercise starts with the exercises for the same primary muscles.
  One tap shows all exercises. The substituted exercise itself is not offered.
- Adding a new gym requires only its name; no upfront exercise assignment is
  needed. Variants marked `allGyms` (for example free weights or body weight)
  are available automatically in every gym. Variants marked `selectedGyms` can
  belong to one or several gyms and share one progression history across those
  gyms.
- Each gym has its own weight unit (kg or lb) or follows the default unit. The
  default unit also applies without a gym and in statistics. Workouts at a gym,
  their history and suggestions use the unit of that gym.
- Weights are stored in kilograms, so switching a unit or a gym only changes the
  shown number. Suggestions use weights that can be loaded in the unit of the
  gym: a step of 2.5 kg counts as 5 lb.
- A gym can be marked as **inactive** in the settings, for example after moving to
  another one. It is then not offered or preselected before a workout. Its
  workouts, history and machines stay, and it can be made active again.
- Starting a session optionally selects a gym (preselected: the last one).
  "No gym" offers all variants.
- The preselected variant of an exercise is the one last trained on the same
  training day, otherwise the last one trained at all, otherwise a variant
  assigned to the selected gym.
- If the selected gym has no variant for a plan exercise, the user can resolve
  it directly in the active session: adopt an existing variant for this gym
  (sharing its history), create a new variant for this gym, pick a substitute
  or skip the exercise for this session.
- Switching the variant during a workout offers the variants available in the
  selected gym. Those of other gyms are behind the separate entry "From other
  gyms", which names their gyms. Choosing one keeps its shared history. It is
  assigned to the selected gym when a workout with logged sets of it is saved, so
  trying it out, switching back or discarding the workout changes nothing.
- Sets are logged for a variant. An exercise without one, also when no gym is
  selected, asks for the equipment before its first set.
- Weight kinds: absolute weight, added weight on top of body weight, assisted
  (body weight minus assistance), body weight only.
- Optional **base weight** per variant (for example `35 kg` base counterweight
  on an assisted dip machine, a `40 kg` leg press sled, or a `20 kg` barbell).
  Sets continue to record net assistance, total load, or added load; the active
  workout and input overlay live-display the concrete machine or plate setting
  (assisted: `baseWeight + assistance`, e.g., `−25` logged → **On machine:
  −60 kg**; absolute: `max(0, total − baseWeight)` plates; added:
  `baseWeight + added`).
- A gym can have named **plate sets** (German: *Scheibensätze*), for example one
  for free weights and one for the leg press. Each lists its plate weights and
  optionally how many single plates exist. One of them is the default of the gym.
- Variants with absolute or added weight can turn on the **plate calculator**,
  loaded per side or in total. A variant uses the default plate set of the gym
  unless another one is chosen for it there.
- With the calculator on, a workout at a gym shows the plates for the next set
  and for an entered weight, for example "25 + 5 + 2.5 kg per side". The base
  weight is subtracted from absolute weights; added weight is loaded directly.
  If the plates cannot reach the weight, the nearest possible weight and the
  difference are named. Of several combinations, the one with the heaviest
  plates is shown. The normative examples are in
  [`spec/plates/cases.json`](../spec/plates/cases.json).
- Tapping the plates during a workout switches, edits or creates a plate set. A
  new one is assigned to the variant in this gym right away.
- **Body weight** is an optional log of dated weights in the default unit (20 to
  500 kg). The statistics tab shows the latest one with its development and the
  history, where entries are changed and deleted. Once a weight is logged, the
  set input names the total load for added, assisted and body weight exercises
  ("With body weight: 98.2 kg"). Logged sets, suggestions and records never use
  the body weight, and nothing requires one.
  - The week on the start screen has a row with the latest weight and its age.
    One tap logs a new weight.
  - After a workout, the summary shows an estimate of the active calories. The
    real duration counts, but at most four minutes per logged set over the whole
    workout, warm-up sets included, so that waiting for a machine adds nothing.
    A shorter workout is not topped up. Without a logged weight a small line offers
    to log one instead, and if the weight is more than 30 days away from the
    workout, a small line names it.
  - The training calendar marks days with a weight and lists them below the
    workouts of the selected day, where weights are added, changed and deleted.
    The calendar opens with today selected.
    A legend above the calendar explains the marks for workouts, planned workouts
    and weights.
  - A switch in the settings, on by default, hides all of this and turns off the
    parts of the health store that need the body weight. If weights exist, the
    app asks whether to keep them, delete them, or also delete the ones it wrote
    to the health store. It also asks when only the health store still has some,
    even if writing to it was turned off before.
- **Apple Health and Health Connect** are optional and off by default. Separate
  switches write new workouts, include estimated calories, write body weights
  and read them. Each switch asks only for its own permission; Apple Health
  asks for reading and writing body weights together.
  - A workout is written as strength training with its title, start and end.
    Changing or deleting it later updates the record; workouts from before the
    opt-in are not added.
  - Active calories are the same estimate as in the summary, named as such
    in the settings, and left out without a logged body weight.
  - Every record has a fixed id, so nothing is written twice. Weights that several
    apps recorded for the same minute are read once, and weights that were deleted
    in the app are not read again.
  - Saving in the app never waits for or depends on the health store. Failed writes
    are repeated when the app is opened, and a missing permission is explained
    with a way to the system settings.
  - Turning off a switch asks whether to keep or delete what the app wrote for it,
    if there is anything. Without calories, the workouts are written again. The
    data in the app stays either way.
  - Deleting all workouts or all data in the app does not touch the health store.
- Metric kinds: weight × repetitions; distance × time (stored, no UI in 1.0).

## Guided training

- Start the next (or any) day of a plan, or start a **free workout without a
  plan**, optionally choosing a gym. Free workouts allow adding exercises on
  the fly; logged sets feed variant history, weight suggestions and statistics
  normally, while leaving the plan cycle unchanged.
- The active workout shows a horizontal strip of individual exercises at the
  top plus one exercise at a time: name, target repetitions, suggested weight
  with a short rationale, machine settings (sliders icon) and the values of the
  last session of this variant on the same training day (see
  [weight suggestions](#weight-suggestions)) in a tabular set list.
- The strip shows an exercise whose variant has a main image as that image with
  its number instead of its name, other exercises by name. The selected exercise
  has a frame, a completed one a check mark, a skipped one a skip symbol, and a
  superset a link, so that no state depends on color alone. The screen reader
  names the exercise and the variant.
- The exercise details of the workout start with what is needed at the machine:
  machine settings and instructions. The trained muscles come next, with the
  names beside the figure, and the history of the variant follows.
- Tapping the machine settings edits them without leaving the workout; they are
  saved in the variant. While a variant has none, a row offers to add them,
  except for equipment with nothing to adjust: barbell, dumbbell, kettlebell,
  pull-up bar, dip station, dip belt, resistance band and body weight.
- Sets are checked off sequentially: only the next unlogged set is active to
  check off (later unlogged sets are muted and disabled until the preceding set
  is logged; tapping a logged green checkmark resets it). No separate "set
  logged" popup is shown because the completed row provides direct visual
  feedback.
- Tapping any weight, repetition or RIR cell opens a slide-up input overlay
  with a numeric keypad, steppers and quick-pick pills. The repetition pills of
  a working set cover its target range. "Confirm & check off"
  appears in the overlay only for the next unlogged set; editing later or
  already logged sets shows only "Done". Typing replaces the shown value. A set
  is only logged with a weight (0 is allowed) and at least one repetition, and a
  weight far above the usual one has to be confirmed.
- Target repetitions and rest of an exercise can be changed for the running
  workout. A rest of 0 seconds starts no timer.
- The set list shows the rest of the exercise. Tapping it changes the rest from the
  next one on, for this workout only; plan and exercise keep theirs. The most specific
  rest applies: running workout, plan, exercise, 90 seconds. Exercises added during a
  workout use the default of the exercise, and so does a substitute unless the plan
  or the user set a rest.
- Extra working sets and notes per exercise are supported.
- Settings offer one additional column in the set list: **Off** (default), **RIR**
  or **10RM**. RIR can always be entered in the input overlay and may stay empty.
- The 10RM column shows the estimated 10RM of each working set (from the same formula
  as the estimated 1RM, one decimal, in the unit of the user). Below it stands the
  comparison with the same set of the previous session: better (▲), about equal (≈) or
  lower (▼), with the difference. Equal is the whole number of repetitions that
  comes closest to the previous 10RM at the current weight; every repetition more is
  better, every one less is lower. Bodyweight exercises have no 10RM and compare the
  repetitions. So do exercises with added weight or assistance, but only at the
  same weight, because the formula says nothing about them without the body weight.
  Without a previous set there is no comparison. The column is calculated and cannot
  be edited.
- Set types: warm-up and working. Tapping `+ Warm-up` adds one warm-up set
  derived from the working weight (for example 60 % × 8, further sets
  75 % × 5). A plan day starts with the planned warm-up sets before the working
  sets, with the same values as if they were added by tapping. Those that are
  neither logged nor deleted follow a change of the variant or the exercise. If
  a lower weight is accepted after a break or a standstill, they follow it too,
  unless they were edited. The trash icon below the sets
  deletes the last open working set, never a logged one. Any set (warm-up or
  working) can be deleted in its input. Both show an undo banner. A deleted set
  does not come back when the variant or the exercise is changed afterwards.
- The card of the current exercise has one icon, level with the name, for its
  actions: details, superset, skip, swap and remove. A tap anywhere else on the
  card opens the details, except on its other buttons. A small arrow shows that
  the card can be tapped.
- Day overview (`List`) with all exercises in the session; reorder by drag and
  drop, choose "next" when a machine is taken, add an extra exercise, or
  substitute, skip or remove one. Exercises can also be reordered in the strip
  (long press and drag, the others move aside; near an edge the strip scrolls
  evenly, at a speed that allows a drop between exercises that were not visible)
  and removed from the actions menu of the current exercise. Removing can be undone. Sets already logged are
  kept when an exercise is skipped or substituted. The plan itself does not
  change. The overview also offers finishing the workout at any time.
- Moving an exercise during a session follows the same rule as in the plan
  editor: only that exercise moves, and a superset with something in between
  dissolves.
- Supersets appear as individual, visually linked exercises in the top exercise
  strip and alternate automatically (`A1 → B1 → rest → A2 → B2`). Depending on
  machine availability, exercises can be split or linked into a superset
  directly during the session without changing the plan. Linking moves the
  partner next to the exercise. The numbering is the same as in the plan.
- Rest timer starts after each logged set (after the final exercise in a
  superset, and not after the last open working set of the workout). After a
  warm-up set it runs for at most 60 seconds, or for the rest of the exercise if
  that is shorter, and a superset stays on the exercise. The timer notifies
  when it ends, naming the exercise that is next, and shows an interactive Live Activity on the Lock Screen. There
  is never more than one Live Activity. When the timer reaches `0:00`, it stays
  visible as "Rest finished" with quick extend buttons (`+15 s`, `+30 s`) and a
  dismiss control. While the app is open, the end of a rest is signaled on
  every tab with a haptic pattern and a highlighted timer or mini-bar. Without
  a running timer, a rest with the duration of the current exercise can be
  started manually.
- The Live Activity shows the next set in the order of the workout, not the
  exercise that is open in the app: it stays on the exercise of the last logged
  set (in a superset on the partner whose turn it is) while that has open sets,
  then moves on to the next open exercise. It logs the set with the entered values. When they differ
  from the suggested weight and reps, a second button logs the suggestion
  instead, and both buttons show their values. Without a suggestion, for
  bodyweight exercises and for unchanged values there is only one button, because
  it already logs the suggestion. Resting, rest finished and ready each have
  their own icon, label and badge, never only a different color. Only a running
  rest and a finished workout have a green background. When a rest ends while the
  app is suspended, iOS itself switches the Live Activity to "Rest finished"; it can do
  this with a delay. The background is always
  opaque, so that the text stays readable on every wallpaper. The rest timer in the app
  is green while it runs, too. Android offers the same in the workout
  notification.
- On Android the workout notification takes the place of the Live Activity. From
  Android 16 on it is a Live Update: it stays at the top of the lock screen, and
  a chip in the status bar shows the countdown, `0:00` when the rest is over, or
  the completed and planned sets. A dismissed Live Update stays a normal
  notification for the rest of the workout.
- Sessions can be minimized to a persistent mini-bar above the tab bar,
  finished, cancelled while incomplete, and edited later; duration is recorded.
  A workout is finished from the overview; once no working set is open, a
  prominent finish button also appears at the bottom of the workout screen.
  Discarding or replacing a workout with logged sets has to be confirmed and
  names how many sets are lost.
  While a session is in progress, the primary button on the Training tab resumes
  it instead of starting a new one.
  Once all non-skipped working sets of a plan workout are completed, the finish
  dialog offers saving or returning to the session without a discard option.
  Adding a set or an exercise afterwards brings the option back until the
  addition is logged. A free workout can always be discarded.
- After saving, a "Workout complete" screen shows duration, working sets, volume
  (weight × repetitions, without assistance) and each exercise, and names what
  improved compared with the previous session of the same variant: more weight,
  more repetitions at the same top weight, or a new record.
- Logged workouts open read-only. Changing or deleting one requires the explicit
  edit mode, whose changes are only stored with "Save". There, sets and
  exercises can be added, changed and deleted.
- In-progress workouts (exercises, sets, weights, repetitions, RIR, supersets,
  notes and selected exercise) are continuously persisted locally, and both
  workout duration and rest timers rely on timestamps so reopening the app
  automatically restores the active session until it is explicitly finished,
  discarded or replaced. A workout that cannot be stored when it is finished stays
  active, and the app shows the error.

## Weight suggestions

Suggestions are computed deterministically from the history of the same
variant. They never change data on their own; a set counts only when the user
logs it. The normative examples are in
[`spec/progression/cases.json`](../spec/progression/cases.json).

The history of a variant is the sessions of the same training day, because the
exercises done before change what is possible. If the variant was never trained on
that day, for example after switching to another plan, all its sessions count. In a
free workout all sessions count as well. The previous values in the set list,
the suggestions, stagnation and the start values without suggestions all use this
history.

1. The working weight is the weight of the first working set. Warm-up sets do
   not count for working weight or progression.
2. All working sets of the last session were done at the working weight and
   reached the upper end of the range → increase the working weight by one
   step (or to the next available weight); target per set = the repetitions that
   match the estimated 10RM of the same set of the last session at the new weight,
   to the nearest whole number and within the range. The target is the lower end of
   the range for planned sets that the last session did not have, for bodyweight
   exercises and for exercises with added weight or assistance.
3. Otherwise → same working weight; target per set = last repetitions + 1, within
   the range. A later set that was lighter than the first keeps its own weight. Once
   it reaches the upper end of the range, it moves up one step, at most to the working
   weight, with a target as in rule 2. So it catches up, and rule 2 applies again.
   Planned sets that the last session did not have use the weight of the set before
   them and the lower end of the range. A later set that was heavier returns to the
   working weight, unless rule 9 applies.
4. Within a session: a set below the lower end of the range → suggest one step
   less and at least the lower end of the range for the remaining sets, including
   added ones. Sets that are planned lighter anyway keep their weight. Correcting that
   set brings the former values back, and values the user entered stay. The next
   session starts with the previous working weight again.
5. Already the first working set below the lower end → the next session starts
   one step lower, and heavier sets aim for the lower end of the range. Sets that were
   not heavier than this new weight continue as in rule 3.
6. Stagnation: three sessions of this history without progress (neither
   more repetitions nor more weight, in any set) → the variant is flagged and a reset is
   suggested. It applies only after confirmation.
   - Repetition reset, if all sets were close to the upper end of the range: same
     weight, two repetitions less per set than last time, or one less if the range
     is less than four wide (3–5). Close means that no set misses more repetitions
     to the upper end than the reset takes off, and that together they miss at most
     one per set. 15, 15, 13 in the range 10–15 becomes 13, 13, 11.
   - Weight reset otherwise, for a fixed number of repetitions, and if the variant
     stagnates again at the same weight after a repetition reset: about 90 % of the
     working weight, rounded to the nearest step or available weight, but at least
     one step lower. Sets that are planned even lighter keep their weight. Without a
     lower weight only the stagnation is shown.

   A repetition reset starts the count of three sessions again. The next session
   counts as one if no set has more repetitions than before and the total is lower
   by at least one per set.
7. No history → no suggestion; the user enters the starting weight. Each
   logged working set then pre-fills its weight in the remaining open sets.
8. Break: more than two weeks since the exercise was last done, in any variant and
   on any day → the last session is repeated without an increase, each set with its own
   weight unless it was heavier than the first. Only rule 5 still
   lowers the weight, and rule 6 does not apply. If other exercises have not trained
   its primary muscles for more than three weeks either, a weight about 10 % lower
   is suggested, after more than six weeks about 20 %, rounded like a reset. It
   applies only after confirmation. An exercise without primary muscles counts on
   its own.

9. Heavier start: a later working set of the last session was heavier than the first
   one, reached the lower end of the range and has a clearly higher estimated 10RM (at
   least one repetition more than would match) → start with the weight of the best of
   these sets. The sets up to the best one aim for its repetitions, later ones for the
   repetitions that match them at this weight, within the range. Planned sets that the
   last session did not have start at the lower end. The rule takes precedence over
   rules 3, 5 and 6 and does not apply after a break (rule 8), to bodyweight exercises
   or with added weight or assistance. It can be turned off in the settings, for
   example for sets that get heavier on purpose, and is on by default.

A workout of the plan that starts with such a lighter weight asks once: apply it to
all exercises, decide for each exercise, or keep all weights. The question lists all
exercises after a break with the former and the lighter weight. Deciding later, or closing the question, leaves the
suggestion at each exercise. It names the length of the break and offers to use the
lighter weight or to keep the current one. Exercises added during a workout show it
there as well.

Suggestions can be turned off in the settings; they are on by default. Without
them:

- Each working set starts with the weight and repetitions of the same set in the
  last session of its history. Sets the last session did not have repeat its last
  one. The values stay until the user changes them, also when another set is logged
  with different values. Rule 7 still applies without history.
- The workout shows no reason, no reduction, no reset and no question after a break, and neither the Live
  Activity nor the Android notification offers a suggestion. The statistics still
  show stagnation, but no suggested reset.
- Added warm-up sets are still derived from the working weight.
- A change during a running workout applies at once to open sets the user has not
  edited.

## Statistics

| Statistic | Content | Period |
|---|---|---|
| Volume per muscle group | Working sets and tonnage per week, with a bar for the sets in relation to the group with the most; primary counts fully, secondary half | week, 4 and 12 weeks |
| Progress per variant | Estimated 1RM (Epley) and top set; repetitions for variants without additional weight, the least assistance for assisted ones | all history |
| Frequency | Sessions per week, days since each training day | 12 weeks |
| Records | Best weight, repetitions at weight, estimated 1RM per variant | all history |
| Stagnation | Variants without progress for n sessions, per day of the active plan | current |

The statistics start with the exercises that matter now, in this order:

1. A notice when variants stagnate. It opens the variant, or a list of several.
2. **Pinned** variants, in the order in which they were pinned. Without one the
   section is missing.
3. **Exercises in the plan**, one day of the active plan at a time. The day trained
   last is selected first. Each exercise stands for the variant that was last used on
   that day, otherwise for the one trained last. Exercises without sets are listed as
   not trained yet.
4. **Recently trained** variants of the last 12 weeks that are not listed above, at
   most six. Without a plan and pins, the last trained ones are listed even if they
   are older.
5. **All exercises**, a page with every variant that has sets, also of former plans,
   with the search and filters of the exercise library.
6. Muscles per week (the five with the most sets, and a page with all of them),
   frequency and body weight.

Each row shows the last top set or the time of the last session, a line and the change
in the last 12 weeks, or a mark when the variant stagnates. The line shows the
estimated 1RM, for variants without additional weight the repetitions and for assisted
ones the assistance, where less is better. A row opens the page of the variant with
its progress, its records and the button that pins it. Pins belong to the device and
are not part of backups. Combined variants stay pinned as the kept one.

## Exercise library

- Common exercises are present from the first start, each with variants for the
  usual equipment, muscle groups and a short description. They are defined in
  [`spec/standard-exercises.json`](../spec/standard-exercises.json) with fixed
  ids and original texts in English and German.
- Once added, they are user data like own exercises: they can be edited and
  deleted, and a deleted one does not come back. An exercise that already exists
  under the same or another common name is not added again.
- The exercise details show the trained muscles on a figure from the front and
  the back. Primary and secondary muscles have different colors, and their names
  are listed with it.
- The exercise details and the active workout list the last three workouts with
  the exercise or variant and open all of them, grouped by month. Each entry
  names the training day, date, all working sets, variant and gym and opens the
  workout. The history can be limited to one variant.
- The best set of each variant is marked in the workout that reached it first:
  most load, then most repetitions. Less assistance is more load. Variants are
  not compared with each other, because their weights are not comparable.
- Every standard variant has instructions with **Setup** (machine settings,
  stance, grip) and **Execution**. The exercise details and the active workout
  show them as numbered steps: one per sentence, or one per line if the user
  wrote several lines. With several variants, the exercise details show the
  instructions of a chosen one. Own exercises with the same name and equipment
  show them too, also when the equipment has an addition in parentheses such as
  "Machine (Hall 2)".
- Setup and execution can be changed per variant, also for own exercises without
  a standard text. "Reset to default" returns to the standard text. Own texts
  are part of the backup.
- Names and descriptions of standard exercises follow the app language. Text the
  user changed keeps its wording.
- Importing a backup replaces standard exercises and variants the user has not
  changed with the version in the backup. An unused standard exercise gives way
  to an imported own exercise with the same name.
- Own photos and short videos per variant are recorded with the camera or
  picked from the photo library and stored locally. External videos are only
  linked, never copied into the app. A link is a web address (http or https);
  an address without a scheme gets https. Any other link cannot be saved and is
  dropped when a backup is imported, and the host of a link is shown before it
  is opened.
- Previews of these photos and videos are shown below the machine settings in the
  workout, with the variant in the library and in its editor. A preview of a video
  names its length. A tap opens the file in full size, where swiping leads to the
  next one, photos can be enlarged and videos played. Playing a video does not stop
  music from other apps. Without photos and videos nothing is shown in the workout.
- One of the photos of a variant can be its main image, chosen and cleared with a
  star in the editor. Nothing is chosen automatically, and videos cannot be chosen.
  The shown section is adjusted by zooming (1× to 5×) and moving, with a preview of
  the small and the large image; the photo itself stays unchanged. Deleting the
  photo clears the choice. Without a choice everything looks as it did before.
- The main image is shown large at the top of the exercise details, one page per
  variant that has one, and small in the strip of the workout, next to the variants
  of an exercise, in the workout overview and where a variant is chosen in the
  workout.

## AI plan suggestions

- "Export for AI" creates a text with instructions, the current plan, the
  progression rules, gyms and variants, and the last 6–8 weeks per exercise as
  compact JSON, shared through the share sheet to any AI assistant, with an
  optional request in the user's words.
- The assistant answers with a plan proposal in a fixed, versioned JSON schema
  with a reason per change.
- Pasting it into the app validates it against the schema and shows a diff
  (old and new per exercise); accepting creates a new plan version. Days are
  compared by name, and days with the same name in their order. A proposal cannot
  state warm-up sets; exercises that were in the plan before keep their number.
- The app never calls an AI service and never sends data anywhere itself.

## Data, import and export

- Full JSON export and import (backup), versioned by
  [`spec/export.schema.json`](../spec/export.schema.json), as a file through the
  Files app and the share sheet. One entry in the settings creates a backup: the
  user chooses only the data or also photos and videos with their options, and
  then saves or shares the file. The settings also show how many workouts are not in
  a backup yet, without reminding of it, and when a backup was last saved or
  shared.
- An id that a backup file contains more than once is imported once, with its
  first entry.
- An import takes over the default weight unit only while no workout is logged.
  Otherwise the imported gyms keep the unit of the backup as their own.
- Android: if the stored data cannot be read, the app says so instead of
  showing an empty app, and saves nothing until this is solved, so the data is
  never replaced. A copy of the data file can be saved or shared. Starting
  empty moves the unreadable file aside instead of deleting it.
- Later: optional iCloud sync.
- iOS: if the stored data cannot be opened when the app starts, the app says so
  instead of stopping. It offers to try again, to share a copy of the data
  files and to start with empty data. Starting empty sets the unreadable files
  aside instead of deleting them.

## Settings

- Appearance can be set to System, Light or Dark (applied immediately).
- Language can be set to System, English or German. A change applies
  immediately to all texts, dates and numbers, to a running Live Activity and to
  a pending rest notification; a running workout continues unchanged. System
  follows the language chosen for the app in the iPhone settings.
- The notification at the end of a rest can be turned off. Its sound is the
  default one (at first), a bell, a gong, silent, or an audio file
  of the user. Choosing a sound plays it once. Only the start of a longer file is
  used (up to 30 seconds, a limit of iOS). The copy of the file stays on the
  device and is not part of a backup. A change
  applies to a running rest. The rest timer, the Live Activity, the Android
  workout notification and the feedback in the open app do not depend on it. If
  the system does not allow notifications, the settings say so and lead to the
  system settings.
- Settings show the installed version with its build number, including the beta
  suffix, for example `1.0.0-beta.2 (318)`.

## Distribution

- Regular App Store release as a free app without in-app purchases; TestFlight
  only during development.
- Requires a unique App Store name, a privacy policy (privacy label "Data Not
  Collected") and a declared trader status under the EU Digital Services Act.
