---
name: export-format
description: Rules for the versioned JSON export and backup format, the AI exchange format and importers in Just Another Gym App. Use when changing spec/export.schema.json, the export or import code, the AI export text or plan proposal schema, or adding an importer.
---

# Export format

Exports are backups users rely on and the contract between platforms. An
export written by any released version must remain importable by every later
version.

## Contract

- [`spec/export.schema.json`](../../../spec/export.schema.json) defines the
  format (JSON Schema 2020-12). The top-level `formatVersion` is an integer.
- `GymCore` exposes the current version; a test checks that it matches the
  schema.
- Identity is the `id` (UUID) of each object; imports merge or skip by `id`,
  never by name.
- Times are ISO 8601 in UTC; weights are numbers in kilograms, never localized
  strings. `weightUnit` states the unit of the numbers (older files may use
  `lb`); `defaultWeightUnit` and the `weightUnit` of a gym only state what the
  app shows.
- `externalVideoURL` is a web address (http or https). Text without a scheme
  gets `https://`, any other value is dropped, on import as well as when a
  variant is saved.

## Backup with photos and videos

- [`spec/media-backup.schema.json`](../../../spec/media-backup.schema.json)
  describes the ZIP archive: the backup, a list of media and the media files,
  stored without compression. The archives in `spec/media-backup/` are read by
  the tests of both platforms.
- Media files are recognized by their id, never by content or place. Paths in
  the archive follow from the id; never use a path from a file.
- Read and write part by part, and use a file only after its checksum matched.

## Backup with photos and videos

- [`spec/media-backup.schema.json`](../../../spec/media-backup.schema.json)
  describes the ZIP archive: the backup, a list of media and the media files,
  stored without compression. The archives in `spec/media-backup/` are read by
  the tests of both platforms.
- Media files are recognized by their id, never by content or place. Paths in
  the archive follow from the id; never use a path from a file.
- Read and write part by part, and use a file only after its checksum matched.

## Changing the format

| Change | Version | Required |
|---|---|---|
| New optional field, new object type | same | Importers ignore unknown fields; document the field in the schema |
| New required field, renamed or removed field, changed meaning | +1 | Import of every older version still works (upgrade step in `Core`), tests with a fixture per older version |

- Change the schema, `Core` and the fixtures in the same pull request.
- Fixtures live in `Core/Tests/GymCoreTests/Fixtures` and are synthetic.
- A format version increase is a breaking change for other implementations;
  mention it in the pull request.

## AI exchange

- The export for AI contains instructions, the plan, rules, gyms, variants and
  recent history as compact JSON. It contains no personal data beyond training
  data and the user's own request.
- The plan proposal schema is part of `spec/` once implemented. The app
  validates a pasted proposal against it and shows a diff; invalid input is
  rejected with an explanation, never partially applied.

## Importers

- Importers are pure functions in `Core`: input text or data in, a preview
  model with warnings out. Writing to SwiftData happens in the app only after
  the user confirms the preview.
- Parsers are strict about structure and lenient about formatting. Unknown
  content becomes a warning, not a crash.
- An id that a file contains more than once is imported once, with its first
  entry. Stored data never holds two objects under one id.
- Never commit real exports; build fixtures with invented values.
