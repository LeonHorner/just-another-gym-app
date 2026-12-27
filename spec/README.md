# Specifications

Platform-neutral contracts. Every implementation of the app (iOS today,
possibly others later) must satisfy them.

| File | Content | Normative |
|---|---|---|
| [`export.schema.json`](export.schema.json) | Export and backup format (JSON Schema 2020-12) | Yes; version 1 is a draft until the first release |
| [`media-backup.schema.json`](media-backup.schema.json) | Backup with photos and videos: layout of the ZIP archive and its list of media (JSON Schema 2020-12) | Yes; version 1 is a draft until the first release |
| [`media-backup/`](media-backup) | Example archives that every implementation can read | Yes |
| [`standard-exercises.json`](standard-exercises.json) | Exercises, variants and instructions that ship with the app. Ids never change; a removed id is never reused | Yes |
| [`muscle-map.json`](muscle-map.json) | Figure with the muscle groups, drawn by [`tools/muscle-map/draw.py`](../tools/muscle-map/draw.py) | Yes |
| [`progression/cases.json`](progression/cases.json) | Weight suggestion test cases | Yes |
| [`plates/cases.json`](plates/cases.json) | Plate calculator test cases | Yes |

Rules for changing them are in the
[progression-rules](../.agents/skills/progression-rules/SKILL.md) and
[export-format](../.agents/skills/export-format/SKILL.md) skills. All values
are synthetic.
