---
name: data-migration
description: Rules for changing the SwiftData schema and stored data in Just Another Gym App - VersionedSchema, SchemaMigrationPlan, lightweight versus custom stages, migration tests with data in the old format. Use whenever adding, renaming or removing a model, property or relationship, or changing how stored data is interpreted.
---

# Data migration

Users' training history exists only on their device. A broken migration loses
it irrecoverably, so schema changes are treated like database migrations.

## Rules

- Every model belongs to a `VersionedSchema` (`SchemaV1`, `SchemaV2`, …) from
  the first release on. The app's `ModelContainer` uses the latest schema and a
  `SchemaMigrationPlan` that lists all versions in order.
- **Never change a released schema version.** A change creates a new version
  and a migration stage. "Released" means: shipped in a TestFlight or App Store
  build. Before the first release, `SchemaV1` may change freely.
- Prefer lightweight stages (adding optional properties, adding models,
  renaming with `@Attribute(originalName:)`). Use a custom stage when data must
  be transformed, and keep its transformation in `Core` as a pure function
  where possible so it is testable on any platform.
- Never delete user data in a migration. Removing a property that held data
  requires a decision in `docs/architecture.md` and, if the data matters,
  moving it first.
- Unique identifiers (`UUID`) never change; they are also the identity in
  exports.
- A schema change that affects exports also follows the
  [export-format skill](../export-format/SKILL.md).

## Tests

- Each custom stage has a test that creates a store in the old schema with
  synthetic data, runs the migration and checks the migrated data.
- Lightweight stages get at least a test that opens a store created with the
  previous schema.
- Migration tests use files in a temporary directory, never the user's store,
  and run in CI on macOS.

## Pull request

State the schema versions involved, whether stages are lightweight or custom,
and how existing data is preserved. Mark the pull request as needing careful
review.
