---
name: progression-rules
description: Domain rules and vocabulary for weight suggestions in Just Another Gym App - working weight, warm-up versus working sets, double progression, in-session reduction, stagnation reset, weight steps and available weights, and the normative test cases in spec/progression. Use when working on weight suggestions, working weight, stagnation or statistics that read training history.
---

# Progression rules

Weight suggestions are deterministic and identical on every platform. The
rules are described in
[`docs/requirements.md`](../../../docs/requirements.md#weight-suggestions);
[`spec/progression/cases.json`](../../../spec/progression/cases.json) is
normative. If the description and the cases disagree, stop and ask.

## Vocabulary

| Term | Meaning |
|---|---|
| Variant | A concrete way to do an exercise (equipment, machine, gym). History and progression belong to the variant. |
| History | Sessions of a variant on the same training day, or all of its sessions if it has none on that day or the workout is free (`workingSetHistory`). |
| Set type | `warmUp` or `working`. Only working sets count. |
| Working weight | Weight of the first working set of a variant in a session. |
| Repetition range | `min`–`max` per plan exercise (presets 6–10, 8–12, 10–15). |
| Weight step | Increment of a variant (for example 2.5 kg), or an ordered list of available weights for machines with uneven stacks. |
| Next weight / previous weight | One step up or down, or the neighboring entry in the list of available weights. |
| Weight kind | `absolute`, `added` (body weight plus load), `assisted` (body weight minus assistance), `bodyweight`. For `assisted`, more assistance means less load: "increase" moves to less assistance. |
| Stagnation | The last three sessions of the history have the same working weight and no working set in the second or third session has more repetitions, or more load with at least `min` repetitions, than the same set in the first of the three. |
| Reset weight | 90 % of the working weight, rounded to the nearest step or available weight; exact ties round down. At least one step lighter than the working weight; none if there is no lighter load. |
| Repetition reset | Same weight with two repetitions less per set (one if `max` − `min` < 4), instead of the reset weight. Only if all sets are at the working weight, none misses more repetitions to `max` than the reset takes off and together they miss at most one per set. Not for ranges less than two wide, and once per working weight. The three sessions of a stagnation count again from the reset. |

## Rules (summary)

1. Working weight = first working set; warm-up sets are ignored.
2. All working sets at the working weight and at `max` → next weight, target per
   set = repetitions that match the estimated 10RM of that set, within `min`–`max`.
   `min` for additional planned sets and for every weight kind but `absolute`.
3. Otherwise → same weight, target per set = last repetitions + 1, within
   `min`–`max`. A lighter later set keeps its own weight; at `max` it moves up one step,
   at most to the working weight.
4. In a session, a set below `min` → suggest the previous weight and at least `min`
   for the remaining sets, unless they are planned lighter; the next session starts at
   the old working weight.
5. First working set below `min` → next session starts at the previous weight; lighter
   later sets keep their own.
6. Stagnation → flag and suggest a repetition reset if the sets are close to `max`,
   otherwise a reset to about 90 %, rounded to the nearest step or available
   weight, at least one step lighter; applied only after confirmation.
7. No history → no suggestion.
8. More than 14 days since the exercise → repeat the last session, no increase and
   no stagnation reset. More than 21 days since its primary muscles were trained →
   also suggest a weight 10 % lower, more than 42 days 20 %; applied only after
   confirmation.
9. A later set was heavier than the first, at least at `min` and clearly better by
   estimated 10RM (`absolute` only) → start with its weight, before rules 3, 5 and 6
   but not after a break. The user can turn it off (`ProgressionOptions`; `options` in
   the cases).

## Working on the rules

- Change cases first, then code: add or update a case in
  `spec/progression/cases.json`, see it fail in `swift test`, then implement.
- Every case has a unique `id`, the `rule` it covers and a one-line
  `description`. Never renumber or reuse ids; remove a case only with a reason
  in the pull request.
- A rule change updates the cases, `Core` and `docs/requirements.md` in the
  same pull request and adds a dated entry to `docs/architecture.md`.
- Rounding: weights are compared and rounded in the smallest unit of the
  variant (for example 0.25 kg); never compare floating point values directly.
- Suggestions never change stored data. The app shows them; a set counts only
  when the user logs it.
- Keep test data synthetic. Patterns may be inspired by real training logs, but
  values and dates are invented.
