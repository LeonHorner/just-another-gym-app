---
name: testing
description: Rules and patterns for writing and reviewing automated tests in Just Another Gym App (Swift Testing in Core, SwiftData and UI tests in the app). Use whenever adding or changing behavior, writing or fixing tests, choosing test cases, replacing collaborators with test doubles, or reviewing test quality.
---

# Testing

Every behavior change comes with tests in the same pull request. Test code is
production-quality code: it is read far more often than it is written, and a
neglected test suite ends up silenced and abandoned.

## Choose the right level

| Level | Location | Scope | Runs |
|---|---|---|---|
| Core unit | `Core/Tests/GymCoreTests` | Domain logic in isolation: no file system except fixtures, no real time, no network | every push, macOS, Linux and Windows |
| Spec | `Core/Tests/GymCoreTests` reading `spec/` | Progression cases and export schema version | every push |
| App integration | `App/Tests` (added with the first app feature) | SwiftData mapping with an in-memory `ModelContainer`, view models | CI on macOS |
| Android UI | `Android/app/src/test` (`*UiTests`, Robolectric) | A few critical journeys of the running workout through the real screens | CI on Linux |
| UI | `App/UITests` (added with the first screen) | A few critical journeys in the simulator, screenshots as artifacts | CI on macOS |

Prefer the lowest level that can verify the behavior. Most tests are Core unit
tests; they run without a Mac.

Use [Swift Testing](https://developer.apple.com/documentation/testing)
(`import Testing`, `@Test`, `#expect`, `#require`) for new tests.

## FIRST

- **Fast:** a unit test finishes in milliseconds.
- **Independent:** tests run in any order and in parallel. Each test sets up
  its own state and never relies on what other tests left behind.
- **Repeatable:** same result on every machine and at every time.
  - Never read the current time directly. Production code receives a clock or
    date provider; tests pass fixed values.
  - Use a fixed calendar and time zone (`TimeZone(identifier: "UTC")`) and a
    fixed locale when formatting or parsing.
  - No network. Fixtures are synthetic files in `Core/Tests/GymCoreTests/Fixtures`.
  - Random values only with a fixed seed.
- **Self-validating:** a test passes or fails through assertions, never
  through output that someone has to read.
- **Timely:** write tests together with the code (test-first in `Core`).
  Hard-to-test code is a design problem; fix the design instead of the test.

A failing or flaky test is a defect. Never disable, skip, retry-until-green or
weaken a test to make CI pass; fix the cause or report it.

## Structure: Arrange, Act, Assert

Each test checks one behavior in three visible steps: arrange the inputs, act
once, assert the outcome. Several `#expect` calls are fine when they describe
the same outcome. Do not test several scenarios in one test; use
parameterized tests instead.

## Naming

The name states what is tested, under which condition, and the expected
result, so a failure is understandable from the report alone:
`@Test("increases the working weight when all sets reach the upper bound")`,
grouped in a `@Suite("Progression")`.

## Selecting test cases

1. **Equivalence partitioning:** split the input space into classes that are
   processed the same way and test one representative per class, including
   invalid classes.
2. **Boundary value analysis:** test the values on both sides of each
   boundary.

Examples in this domain: repetitions at lower bound − 1, lower bound, upper
bound − 1, upper bound; the first set versus later sets; exactly two and three
sessions without progress; weight steps versus lists of available weights; a
session without a gym; warm-up sets before working sets; decimal commas and
signs (`+67,5`, `-25`, `+0`) in imports.

Use parameterized tests (`@Test(arguments:)`) for tables of representatives
and boundaries. The progression cases in `spec/` run as one parameterized test.

## Readability over reuse (DAMP over DRY)

Tests are not protected by other tests, so they must be obvious. Prefer
descriptive, slightly repetitive test code over clever helpers. Extract small
builders for construction noise (`aSession(sets: [(60, 10), (60, 9)])`), but
keep the values that matter visible in the test itself.

## Test doubles

Use real values and pure functions wherever possible; `Core` should rarely
need doubles. When a collaborator is slow or non-deterministic (clock, file
access, notifications), inject it through a protocol or closure and pass the
simplest fake. Prefer state verification over interaction verification.

## Test smells to avoid

Obscure tests, conditional logic in tests, duplicated setup that hides intent,
test-only code paths in production, assertion roulette, flaky tests, fragile
tests coupled to implementation details, tests that need manual steps, and
slow tests.

## Before finishing

Run the checks listed in the [quality-check skill](../quality-check/SKILL.md)
and report which tests were added and what they cover.

Further reading: R. C. Martin, *Clean Code* (FIRST); G. Meszaros, *xUnit Test
Patterns* (test doubles and smells); A. Tarlinder, *Developer Testing*.
