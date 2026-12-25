# Implementing issues in Just Another Gym App

- **Read:** the skills table in [AGENTS.md](../../../AGENTS.md#skills) for the affected area, and the relevant parts of `docs/requirements.md` and `docs/architecture.md`.
- **Branch:** `<type>/<issue>-<short-description>`, for example `feat/7-progression-engine`.
- **Test-first is required** for everything in `Core` (progression, statistics, import, export). It is recommended for SwiftData mapping and view models.
- **Weight suggestions:** add or update the cases in `spec/progression/cases.json` first (see the [progression-rules skill](../progression-rules/SKILL.md)).

Additional self-review:

- [ ] Domain logic is in `Core`, not in views; `Core` imports no Apple-only frameworks.
- [ ] Current time only from an injected clock; no force unwraps without a reason; no data leaves the device.
- [ ] `spec/` matches the new behavior.
- [ ] The [quality-check skill](../quality-check/SKILL.md) passes. Checks that need macOS are left to CI and named as such.
