# Just Another Gym App

A strength training app for iPhone and Android that tells you what to lift next.
It guides you through your training day set by set, suggests your weights and
remembers how every machine in every gym is set up. No account, no server, no
subscription: your data stays on your phone.

<p>
  <img src="docs/screenshots/training.png" width="19%" alt="Training tab with the next training day and the last seven days">
  <img src="docs/screenshots/workout.png" width="19%" alt="Active workout with suggested weights, logged sets and the rest timer">
  <img src="docs/screenshots/plans.png" width="19%" alt="Training plan with its days and exercises">
  <img src="docs/screenshots/calendar.png" width="19%" alt="Training calendar with the days of past workouts">
  <img src="docs/screenshots/statistics.png" width="19%" alt="Statistics with training frequency and weekly volume per muscle group">
</p>

<sub>iPhone app with synthetic example data.</sub>

## Download

| | Download | Requires |
|---|---|---|
| **Android** | [**JustAnotherGymApp.apk**](https://github.com/LeonHorner/just-another-gym-app/releases/latest/download/JustAnotherGymApp.apk) | Android 10 or later |
| **iPhone** | [**JustAnotherGymApp.ipa**](https://github.com/LeonHorner/just-another-gym-app/releases/latest/download/JustAnotherGymApp.ipa) | iOS 26 or later and a sideloading tool |

Release notes and older versions are on the
[releases page](https://github.com/LeonHorner/just-another-gym-app/releases/latest).

The app is not in the app stores, so you install it yourself (sideloading):

- **Android:** open the APK on your phone and allow the installation from your
  browser or file manager when asked. Install updates the same way; your data is
  kept.
  - **Automatic update checks:** install
    [Obtainium](https://github.com/ImranR98/Obtainium), tap **Add App** and enter
    `https://github.com/LeonHorner/just-another-gym-app` as the source. Obtainium
    then installs the app from the GitHub releases and tells you about updates.
- **iPhone:** the IPA is **unsigned**. Sign and install it with a tool such as
  [Sideloadly](https://sideloadly.io/) or [SideStore](https://sidestore.io/).
  Keep app extensions enabled so that the rest timer appears on the Lock Screen.
  With a free Apple Account, the app has to be signed again every 7 days.

## What it does

- **Guided workouts.** Your training days rotate in a fixed order, for example
  Push → Legs → Pull, whatever the weekday, and you can skip a day. Log sets with one hand, reorder
  exercises, link supersets or start a free workout without a plan.
- **Weight suggestions you can follow.** Suggestions use double progression with
  [fixed rules](docs/requirements.md#weight-suggestions) and a short reason. The
  same history always leads to the same suggestion.
- **Made for real gyms.** Save each machine with its settings, weight steps,
  photo or video. Variants can belong to one gym, several gyms or all of them,
  and each keeps its own history.
- **Rest timer.** It keeps running on the Lock Screen and in the Dynamic Island
  (iPhone) or in a notification (Android, as a Live Update from Android 16 on),
  with buttons to adjust it.
- **Statistics.** Training frequency, volume per muscle group, progress charts
  and personal records, plus a notice when an exercise stagnates.
- **Plans with history.** Every change creates a new version with a date and
  reason.
- **AI if you want it.** Export your training as text to an assistant of your
  choice and import its plan suggestion. You review every change; the app itself
  never contacts an AI service.
- **Your data is yours.** Full backup and restore as JSON, also between iPhone and
  Android. See the [privacy policy](docs/privacy.md).
- **German and English**, light and dark, kilograms and pounds.

## For developers

| Path | Content |
|---|---|
| `Core/` | Swift package with the domain logic: progression, statistics, import and export |
| `App/` | iOS app (SwiftUI, SwiftData, ActivityKit) |
| `Android/` | Android app (Kotlin, Jetpack Compose) and its Kotlin domain logic |
| `spec/` | shared contracts: export schema, AI plan proposal schema and progression test cases |
| `docs/` | [requirements](docs/requirements.md), [architecture and decisions](docs/architecture.md), [development](docs/development.md), [releasing](docs/releasing.md) |

Contributions are welcome, see [contributing](CONTRIBUTING.md). Report
vulnerabilities as described in the [security policy](SECURITY.md).

## License

Code is licensed under the [GNU Affero General Public License v3.0](LICENSE).
Original exercise descriptions, photos and videos in this repository are
licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
