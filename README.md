# Just Another Gym App

A local-first strength training app for iPhone. It guides you through a planned
training day set by set, suggests weights with double progression, adapts
exercises to the machines of each gym and shows statistics, without an account,
a server or a subscription.

Part of the "Just Another" family of apps, next to JustAnotherBudgetPlanner.

> **Status:** early development. Nothing is released yet.

## Features (planned for 1.0)

- Training days that rotate in a fixed cycle (for example Push → Legs → Pull),
  independent of the weekday.
- Guided training: next exercise, set, target repetitions, suggested weight and
  machine settings; reorder exercises when a machine is taken; supersets; rest
  timer with a Live Activity.
- Gyms and exercise variants: the same plan exercise maps to different machines
  in different gyms; history and progression follow the variant.
- Deterministic weight suggestions based on double progression
  ([rules](docs/requirements.md#weight-suggestions)).
- Statistics: volume per muscle group, progress per variant, records, frequency.
- Plan suggestions from an AI assistant of your choice through export and
  import; the app never calls an AI service itself.
- Import from Alpha Progression's CSV export; JSON backup and restore.
- German and English.

## Repository layout

- `Core/`: Swift package with all domain logic (progression, statistics,
  import and export). No UI frameworks; builds and tests on macOS, Linux and
  Windows.
- `App/`: the iOS app (SwiftUI, SwiftData). The Xcode project is generated from
  `App/project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- `spec/`: platform-neutral contracts: the export format as JSON Schema and the
  progression rules as test cases.
- `docs/`: requirements, architecture and decisions, development and release
  documentation.

## Documentation

- [Requirements](docs/requirements.md)
- [Architecture and decisions](docs/architecture.md)
- [Development](docs/development.md)
- [Releasing](docs/releasing.md)
- [Contributing](CONTRIBUTING.md) and [security policy](SECURITY.md)

## License

Code is licensed under the [GNU Affero General Public License v3.0](LICENSE).
Original exercise descriptions, photos and videos in this repository are
licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
