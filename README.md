# Just Another Gym App

A local-first strength training app for iPhone. It guides you through a planned
training day set by set, suggests weights with double progression, adapts
exercises to the machines of each gym and shows statistics, without an account,
a server or a subscription.

Part of the "Just Another" family of apps, next to JustAnotherBudgetPlanner.

> **Status:** `v1.0.0` prepared on `main` (pre-App Store release). All core
> features and automated tests pass; final on-device verification and App Store
> Connect setup are pending.

## Features (1.0)

- Five-tab iOS 26 interface with selective Liquid Glass on floating chrome and
  WCAG 2.2 AA Alpha-Blue contrast in Light and Dark modes.
- Training days that rotate in a fixed cycle (for example Push → Legs → Pull),
  independent of the weekday, plus **free workouts** without a plan.
- Guided training: tabular set logging with slide-up numeric overlay, sequential
  check-off, live in-session reduction notice, warm-up helper, one-tap delete
  mode with undo, opt-in RIR column (off by default), exercise reordering,
  session-level supersets (split or link on the fly), and a persistent rest
  timer with interactive Live Activity.
- Gyms and exercise variants: `All gyms` or `Selected gyms` sharing one history;
  name-only gym creation and inline variant assignment directly in a workout;
  local photo/video attachments and external links.
- Deterministic weight suggestions based on double progression
  ([rules](docs/requirements.md#weight-suggestions)).
- Versioned training plans with custom or preset rep ranges and change reasons.
- Statistics: frequency, muscle-group volume, Swift Charts progress with
  VoiceOver Audio Graph and data table, records, and manual stagnation reset.
- Plan suggestions from an AI assistant of your choice through export and
  import; the app never calls an AI service itself.
- One-time CSV history import compatible with Alpha Progression's export; full
  versioned JSON backup and restore.
- German and English.

## Repository layout

- `Core/`: Swift package with all domain logic (progression, statistics,
  import and export). No UI frameworks; builds and tests on macOS, Linux and
  Windows.
- `App/`: the iOS app (SwiftUI, SwiftData, ActivityKit):
  - `App/Sources/`: feature views, persistence (`SchemaV1`), view models and
    optional EN/DE starter exercise library.
  - `App/SharedLiveActivity/`: ActivityKit attributes and `LiveActivityIntent`
    actions shared by app and extension.
  - `App/LiveActivity/`: interactive Lock Screen and Dynamic Island widget
    extension.
  - `App/Tests/`: Swift Testing unit tests run on the iOS Simulator in CI.
  The Xcode project is generated from `App/project.yml` with
  [XcodeGen](https://github.com/yonaskolb/XcodeGen).
- `spec/`: platform-neutral contracts: the export schema, AI plan proposal
  schema and normative progression test cases.
- `docs/`: requirements, architecture and decisions, development, releasing and
  privacy policy.

## Documentation

- [Requirements](docs/requirements.md)
- [Architecture and decisions](docs/architecture.md)
- [Development](docs/development.md)
- [Releasing](docs/releasing.md)
- [Privacy policy](docs/privacy.md)
- [Contributing](CONTRIBUTING.md) and [security policy](SECURITY.md)

## License

Code is licensed under the [GNU Affero General Public License v3.0](LICENSE).
Original exercise descriptions, photos and videos in this repository are
licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
