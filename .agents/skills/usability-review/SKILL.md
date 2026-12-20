---
name: usability-review
description: Review Just Another Gym App for usability and accessibility problems without a user study - cognitive walkthroughs of the top tasks, heuristic evaluation of complete journeys and an accessibility audit in the simulator, with findings rated by severity and confirmed by a maintainer. Use when asked for a usability or accessibility review, before a release, or after larger UI changes.
---

# Usability review

A review finds likely problems by inspection instead of by observing users.
Automated reviews produce false positives and miss problems that only appear
across several screens, so the reviewer always works on complete journeys and
every finding stays **potential** until a maintainer confirms it.

## Preparation

1. Read [`docs/ux/users-and-tasks.md`](../../../docs/ux/users-and-tasks.md)
   and pick the top tasks in scope.
2. Run the app with realistic synthetic data (never real training data in
   screenshots committed or posted publicly).
3. Capture each step of each journey in the simulator on a small device
   (iPhone SE size) and a large one (Pro Max size), in German and English where
   wording matters. Without a Mac, use the screenshots from the UI test
   artifacts in CI.

## 1. Cognitive walkthrough of the top tasks

For every step of every top task, answer as a first-time user who knows the gym
but not this app, holding the phone in one hand between two sets:

1. Will the user try to achieve the right effect? (Is the goal clear here?)
2. Will the user notice that the correct action is available?
3. Will the user associate the action with the effect they want? (Label,
   icon, placement)
4. Will the user see that progress is being made after the action? (Feedback)

Every "no" is a finding.

## 2. Heuristic evaluation

Go through each journey at least twice: once to understand the flow, once to
inspect each element. Check against Nielsen's ten heuristics and the
[ux-design skill](../ux-design/SKILL.md), including the ban on deceptive design.

## 3. Accessibility audit

- Run Xcode's Accessibility Inspector audit on every screen in scope.
- Complete each top task with VoiceOver; check labels, order and announcements
  of timers and errors.
- Check the largest Dynamic Type size, Dark Mode, Increase Contrast and Reduce
  Motion.
- Reference the WCAG 2.2 success criterion or Human Interface Guidelines
  section for each finding.

## Severity

| Rating | Meaning |
|---|---|
| 0 | Not a usability problem |
| 1 | Cosmetic; fix if time allows |
| 2 | Minor; low priority |
| 3 | Major; must be fixed before release |
| 4 | Catastrophe; blocks release |

Consider how often it occurs, how much it hinders users and whether they can
overcome it once or are affected every time.

## Report

One finding per row, sorted by severity:

| # | Journey and step | Finding | Heuristic / criterion | Severity | Screenshot | Suggested fix |
|---|---|---|---|---|---|---|

- Merge duplicates that appear on several screens into one finding.
- State what was reviewed (tasks, devices, languages) and what was not.
- Mark every finding as potential; the maintainer confirms or rejects it.
  Confirmed findings of severity 2 or higher become issues; severity 3 and 4
  block the release.

## Sources

- Jakob Nielsen and Rolf Molich, *Heuristic Evaluation of User Interfaces*,
  CHI '90; Jakob Nielsen, *Severity Ratings for Usability Problems*, Nielsen
  Norman Group.
- Cathleen Wharton, John Rieman, Clayton Lewis and Peter Polson, *The
  Cognitive Walkthrough Method: A Practitioner's Guide*, 1994.
- Apple, *Human Interface Guidelines* and *Accessibility Inspector*.
- W3C, *Web Content Accessibility Guidelines (WCAG) 2.2*.
