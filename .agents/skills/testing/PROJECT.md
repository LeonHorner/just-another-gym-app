# Testing in Just Another Gym App

| Level | Location | Scope | Runs |
|---|---|---|---|
| Core unit | `Core/Tests/GymCoreTests` | Domain logic in isolation: no file system except fixtures, no real time, no network | every push, macOS, Linux and Windows |
| Spec | `Core/Tests/GymCoreTests` reading `spec/` | Progression cases and export schema version | every push |
| App integration | `App/Tests` (added with the first app feature) | SwiftData mapping with an in-memory `ModelContainer`, view models | CI on macOS |
| Android UI | `Android/app/src/test` (`*UiTests`, Robolectric) | A few critical journeys of the running workout through the real screens | CI on Linux |
| UI | `App/UITests` (added with the first screen) | A few critical journeys in the simulator, screenshots as artifacts | CI on macOS |

Most tests are Core unit tests; they run without a Mac. Use [Swift Testing](https://developer.apple.com/documentation/testing) (`@Test`, `#expect`, `#require`) for new tests.

## Typical cases

Repetitions at lower bound − 1, lower bound, upper bound − 1, upper bound; the first set versus later sets; exactly two and three sessions without progress; weight steps versus lists of available weights; a session without a gym; warm-up sets before working sets; decimal commas and signs (`+67,5`, `-25`, `+0`) in imports.

Use `@Test(arguments:)` for tables. The progression cases in `spec/` run as one parameterized test.

## Conventions

- Names are sentences: `@Test("increases the working weight when all sets reach the upper bound")`, grouped in a `@Suite("Progression")`.
- Use a fixed calendar, time zone (`TimeZone(identifier: "UTC")`) and locale when formatting or parsing.
- Fixtures are synthetic files in `Core/Tests/GymCoreTests/Fixtures`. Small builders such as `aSession(sets: [(60, 10), (60, 9)])` hide construction noise.
- `Core` should rarely need doubles. Inject a slow or non-deterministic collaborator (clock, file access, notifications) through a protocol or closure.
- Commands: [quality-check skill](../quality-check/SKILL.md).
