# UX design in Just Another Gym App

The app serves people in the middle of a workout: one hand, short glances, sweaty fingers, a rest timer running. The users, their goals and the top tasks are described in [`docs/ux/users-and-tasks.md`](../../../docs/ux/users-and-tasks.md).

## In the gym

- The current set, its target and the primary action ("log set") are visible without scrolling and reachable with the thumb.
- Logging a set as suggested takes one tap; adjusting takes at most a few more. Accidental taps are undoable.
- Text is readable at arm's length: large numbers for weight and repetitions.
- Nothing important depends on reading long text or on precise gestures.
- The rest timer is visible on the Lock Screen (Live Activity).
- Show last time's values and machine settings next to the current set. Use gym terms, and haptics where they help.
- No streak pressure and no guilt messages.

## Platform and accessibility

- Follow the Human Interface Guidelines.
- Support Dynamic Type up to the largest accessibility sizes, Dark Mode and Increase Contrast.
- Every control has a VoiceOver label and value; custom controls expose accessibility actions.
- Touch targets are at least 44 × 44 pt.
- Walk through the affected tasks one-handed.
