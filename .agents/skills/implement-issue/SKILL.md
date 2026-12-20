---
name: implement-issue
description: End-to-end workflow for implementing a Just Another Gym App issue as a pull request, using test-driven development (red, green, refactor) and a self-review before the pull request is marked ready. Use when asked to implement, fix or work on an issue, a bug or a feature.
---

# Implement an issue

## 1. Understand

1. Read the issue, its acceptance criteria, linked issues and open pull requests
   that touch the same area. Check its blocked-by relationships; if a blocking
   issue is still open, stop and ask. Never work directly on `main`.
2. Read the skills for the affected area (see the skills table in `AGENTS.md`)
   and the relevant parts of `docs/requirements.md` and `docs/architecture.md`.
3. Inspect the current code; do not rely on an issue's description of older
   code.
4. If an acceptance criterion is ambiguous or conflicts with the requirements
   or the architecture, ask before implementing.

Create a branch named `<type>/<issue>-<short-description>`, for example
`feat/7-progression-engine`.

## 2. Derive test cases

Turn every acceptance criterion into concrete test cases before writing
production code, using equivalence partitioning and boundary value analysis
(see the [testing skill](../testing/SKILL.md)). Record the list in the pull
request description; it is the specification the tests implement.

If the change affects weight suggestions, add or update the cases in
`spec/progression/cases.json` first (see the
[progression-rules skill](../progression-rules/SKILL.md)).

## 3. Red, green, refactor

Test-driven development is **mandatory** for everything in `Core`
(progression, statistics, import, export) and for **every bug fix**. It is
recommended for SwiftData mapping and view models. Pure layout code may be
tested after implementation.

For each test case or small group of cases:

1. **Red:** write the test and run it. It must fail **because an assertion
   fails**, not because of a compile error or a broken setup. If it passes
   immediately, the test does not test the new behavior: fix the test.
2. **Green:** write the simplest production code that makes the test pass. Do
   not change the test in this phase. If the test turns out to be wrong, stop,
   fix the test deliberately and state the reason in the pull request.
3. **Refactor:** improve names, structure and duplication in production and
   test code while all tests stay green. Keep functions small.

For a bug fix, the first test reproduces the bug and fails on the current
`main`.

## 4. Self-review

Before marking the pull request ready, review the full diff:

- [ ] Every acceptance criterion is implemented and covered by a test.
- [ ] Tests follow the testing skill: FIRST, Arrange-Act-Assert, descriptive
      names, boundaries covered, no test smells, state verification preferred.
- [ ] Domain logic is in `Core`, not in views; `Core` imports no Apple-only
      frameworks.
- [ ] Current time only from an injected clock; no force unwraps without a
      reason; no data leaves the device.
- [ ] No unrelated changes, leftover debug code, commented-out code or TODOs
      without an issue.
- [ ] Documentation, decisions, `spec/` and skills updated where behavior or
      conventions changed.
- [ ] The [quality-check skill](../quality-check/SKILL.md) passes, or the
      checks that need macOS are left to CI and named as such.

## 5. Pull request

- Title: English Conventional Commit describing the complete change.
- Description:
  - **Summary:** what and why; `Closes #<issue>`.
  - **Test cases:** the list from step 2.
  - **Validation:** which tests failed before the implementation and pass
    after it, the commands that were run, and anything that could not run.
- Open the pull request as a draft while work is incomplete. Report the pull
  request URL, the implemented criteria and any open points. Do not merge
  unless explicitly asked.
