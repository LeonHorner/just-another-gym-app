---
name: ux-design
description: Usability, accessibility and interaction design rules for Just Another Gym App - user goals in the gym, one-handed use, feedback, consistency, error handling, Human Interface Guidelines, Dynamic Type, VoiceOver and the ban on deceptive design. Use whenever creating or changing anything users see or interact with.
---

# UX design

The app serves people in the middle of a workout: one hand, short glances,
sweaty fingers, a rest timer running. Design for their goals, not for the data
model. The users, their goals and the top tasks are described in
[`docs/ux/users-and-tasks.md`](../../../docs/ux/users-and-tasks.md); every
screen must support at least one of those tasks.

## Values first

The app exists to help people train, not to maximize engagement. Every
interface decision respects users' time, attention, autonomy and privacy.

**Deceptive design is forbidden.** Do not use, even if a requirement seems to
ask for it:

- streak pressure, guilt messages, false urgency, confirmshaming, nagging or
  repeated prompts,
- hidden information or pre-selected options that benefit anyone but the user,
- obstruction: making export, delete or cancel harder than the opposite action,
- interface interference: visual tricks that steer users to an option.

Generated interface code is known to contain such patterns without being asked
for them (Chen et al., CHI '26), so review generated code for them explicitly.

## In the gym

- The current set, its target and the primary action ("log set") are visible
  without scrolling and reachable with the thumb.
- Logging a set as suggested takes one tap; adjusting takes at most a few more.
  Accidental taps are undoable.
- Text is readable at arm's length: large numbers for weight and repetitions.
- Nothing important depends on reading long text or on precise gestures.
- The rest timer is visible on the Lock Screen (Live Activity).

## Interaction principles

These follow Don Norman's design principles and Jakob Nielsen's usability
heuristics.

- **Visibility of system status.** Every action gives immediate feedback
  (haptics where it helps); long work shows progress.
- **Speak the user's language.** Gym terms, not data model terms.
- **Recognition rather than recall.** Show last time's values and machine
  settings next to the current set.
- **Consistency and standards.** Same word, icon and placement for the same
  meaning; follow iOS conventions.
- **Constraints and error prevention.** Validate input while typing; confirm
  only destructive actions, and prefer undo over confirmation.
- **Error messages** say in plain language what happened and what to do.
- **User control.** Every state can be left; a suggestion is never applied
  without the user.
- **Minimalist design.** Show what the task needs; details on demand.

## Accessibility

Accessibility is a requirement, not an enhancement.

- Support Dynamic Type up to the largest accessibility sizes; layouts adapt
  instead of truncating important values.
- Every control has a VoiceOver label and value; custom controls expose
  accessibility actions.
- Contrast at least 4.5:1 for text (3:1 for large text and controls); support
  Dark Mode and Increase Contrast.
- Never convey information by color alone (for example stagnation flags).
- Respect Reduce Motion; touch targets at least 44 × 44 pt.
- Charts have an accessible summary and the underlying numbers.

## Before finishing

- Walk through the affected top tasks as a first-time user, one-handed, and
  fix anything that requires knowledge the interface does not provide.
- Check the change against the principles above and list deliberate
  deviations in the pull request.
- For larger changes, run the [usability-review skill](../usability-review/SKILL.md).

## Sources

- Don Norman, *The Design of Everyday Things*, revised edition, 2013.
- Jakob Nielsen, *10 Usability Heuristics for User Interface Design*, Nielsen
  Norman Group.
- Apple, *Human Interface Guidelines*.
- W3C, *Web Content Accessibility Guidelines (WCAG) 2.2*, as applied to mobile
  apps.
- deceptive.design, types of deceptive patterns.
- Z. Chen et al., *Deception at Scale: Deceptive Designs in 1K LLM-Generated
  Ecommerce Components*, CHI '26 (arXiv:2502.13499).
