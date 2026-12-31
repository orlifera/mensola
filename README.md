<div align="center">

<img src="docs/images/icon.png" width="112" alt="">

# Mensola

[![Tests](https://raw.githubusercontent.com/orlifera/mensola/badges/tests.svg)](https://github.com/orlifera/mensola/actions/workflows/tests.yml) [![Core coverage](https://raw.githubusercontent.com/orlifera/mensola/badges/coverage.svg)](#tests) [![Version](https://raw.githubusercontent.com/orlifera/mensola/badges/version.svg)](https://github.com/orlifera/mensola/releases/latest)

**A second dock for your Mac, made of small live widgets.**

Weather, tasks, a focus timer, your GitHub reviews and more, in one bar at the edge of the screen.<br>
Native Swift, Liquid Glass, about 2 MB to download.

[**Download**](https://github.com/orlifera/mensola/releases/latest) · [Widgets](#widgets) · [GitHub](#github) · [Privacy](#privacy) · [Build it](#build-it)

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple) ![Swift](https://img.shields.io/badge/Swift-native-F05138?logo=swift&logoColor=white) ![Universal](https://img.shields.io/badge/Apple%20silicon%20%26%20Intel-universal-3D7DFF)

<img src="docs/images/weather.png" alt="The bar at the top of the screen with the weather card open">

</div>

*Mensola* is Italian for *shelf*. It stays on every Space, steps aside for full screen apps, and never takes the keyboard from the app you are working in. There is a [version for Windows 11](docs/windows.md) too, in beta.

## Why you might like it

- **A tile shows it, a card does it.** Glance at the bar, or click a tile to open its card.
- **Light on your Mac.** About 25 MB of memory and well under 1% CPU when idle, measured on an Apple silicon Mac.
- **Fits your screen.** Any edge, four sizes, every display or just one. It can slide away until you need it.
- **Profiles.** One bar for work, another for the rest.
- **Yours.** No account, no tracking, no server. Your data is one file on your Mac.

## Looks

| | |
|---|---|
| Dark | <img src="docs/images/bar-dark.png" alt="The bar in the dark theme"> |
| Light | <img src="docs/images/bar-light.png" alt="The bar in the light theme"> |
| Vivid | <img src="docs/images/bar-vivid.png" alt="The bar in the vivid theme, every tile in its own colour"> |

Liquid Glass needs macOS 26 or later. Earlier versions get the classic blur. The bar follows Reduce Motion, Reduce Transparency and Increase Contrast, and works with VoiceOver.

## Install

For Windows, see [Mensola for Windows](docs/windows.md).

Paste this in Terminal. The same line updates it later.

```sh
curl -fsSL https://raw.githubusercontent.com/orlifera/mensola/main/scripts/update.sh | bash
```

It downloads the latest release, puts Mensola in Applications and opens it. You can [read the script](scripts/update.sh) first.

<details>
<summary>Install by hand</summary>

1. Download `Mensola-arm64.zip` (Apple silicon) or `Mensola-x64.zip` (Intel) from [Releases](https://github.com/orlifera/mensola/releases/latest).
2. Drag Mensola into Applications and open it.
3. macOS will stop it, because the app is not notarized by Apple. Allow it in **System Settings > Privacy & Security > Open Anyway**.

</details>

Press <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>M</kbd> to show or hide the bar. Right-click a tile to resize, move or remove it. Settings and Quit are in the menu bar icon.

## Widgets

| | |
|---|---|
| **Everyday** | Clock and time zones, Weather, Calendar (any iCal address), Countdown |
| **Get things done** | To-do, Note, Focus timer, Water |
| **Your Mac** | Launcher, Most used apps, Now playing, File tray, System, Quick controls, Clipboard |
| **Handy** | Calculator with units and currencies, Colour picker, Divider |
| **For work** | GitHub inbox, GitHub repo, Failing checks, Waiting for you, Live number (any JSON address), Supabase row counts |

<img src="docs/images/todos.png" alt="The to-do card, open under its tile">

<img src="docs/images/settings.png" width="640" alt="The settings window, where you add and arrange widgets">

**Goes well with** [Lanterna](https://github.com/orlifera/lanterna): it dims every window but the one you use, and more so while Mensola's focus timer runs.

## GitHub

<img src="docs/images/github.png" alt="The GitHub inbox card with reviews, pull requests and their checks">

The **GitHub inbox** shows the reviews waiting for you, your pull requests with the state of their checks, the issues assigned to you and your unread notifications. Click a line to open it. The names in the picture are made up.

Open **Settings > GitHub**, create a token with one of the two buttons and paste it.

| Token | Sees | Can change things? |
|---|---|---|
| Read-only (fine-grained) | One account or organisation, no notifications | No |
| Classic, with `repo` and `notifications` | Everything you can see | GitHub allows it. Mensola never does. |

The **GitHub repo** widget shows stars, forks and open issues. Public repositories need no token.

**Failing checks** lists your own repositories whose default branch fails its checks. **Waiting for you** adds up what needs you: reviews, your failing pull requests, issues assigned to you, Claude Code sessions that ask something, and the next event of the calendar on the bar.

The sessions are the ones that Grafite's hooks record in `~/Library/Application Support/Grafite/Claude`; Mensola reads those files and never changes them. [Citofono](https://github.com/orlifera/citofono) shows them all, in a notch on the side of the screen.

## Supabase

Sign in under **Settings > Supabase** with your project address, its publishable key and your own login. The widget counts rows through row level security, so it shows only what your account may see. Never paste a secret or `service_role` key.

You can also build a dashboard of filtered counts and share it as a code: see [private widgets](docs/private-widgets.md).

## Room for the bar

macOS does not let an app reserve screen space. If you arrange windows with [Rectangle](https://rectangleapp.com), turn on **Settings > Position > Match the bar's size** and your windows stay clear of the bar.

## Privacy

- Settings, tasks and notes are in `~/Library/Application Support/Mensola/state.json`. Clipboard history is never written to disk, and copies that password managers mark as secret are skipped.
- The GitHub token and the Supabase session are in your keychain. Your Supabase password is never stored.
- Mensola contacts a service only while you use its widget: Open-Meteo for weather, Frankfurter for exchange rates, GitHub, your Supabase project, and the calendar and JSON addresses you add.
- macOS asks before Mensola controls your music player or dark mode, or takes a screenshot.

Found a security problem? Please report it privately under **Security > Report a vulnerability**, not in an issue.

## Build it

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
xcodegen && open Mensola.xcodeproj
xcodebuild -scheme Mensola -derivedDataPath build test   # the unit tests
./scripts/build.sh                                       # universal app and zips in ./dist
./scripts/install.sh                                     # build and install on this Mac
```

| Folder | What is in it |
|---|---|
| `Sources/Core` | Saved data, parsers, GitHub and Supabase. No interface code, covered by `Tests`. |
| `Sources/Bar` | The panels, placement, slide-away, tiles and cards |
| `Sources/Widgets` | Each widget has a `face` (the tile) and a `card` |
| `Sources/Services` | System readings, clipboard, player, timers, accounts |

**Add a widget:** write a `WidgetInfo` with a face and a card, add it to `Widgets.builtIn`, and it shows up in Settings.

**Try things safely:** set `MENSOLA_DATA=/some/folder` to run on other data than your own. Debug builds then take commands from scripts, see `Sources/App/DebugDriver.swift`. `./scripts/screenshots.sh` takes the pictures on this page that way.

**Release:** push a tag such as `v2.1.0`. GitHub tests the app, builds it and publishes it.

`install.sh` signs with your Apple Development certificate if you have one, so the keychain keeps your sign-ins between builds. That certificate's name can be read inside the app, so do not share that build. Release builds are signed ad-hoc, and after an update macOS may ask once about the keychain, or Mensola may ask you to sign in again.

### The landing page

<https://mensola.netlify.app>, made from `site/`. `scripts/deploy-site.sh` takes the app from the latest release, checks it, fills in the
version, size and checksum, and publishes the page to Netlify. Run it with `DRY_RUN=1` to only build `site/dist`.

## Tests

GitHub runs the tests on every push. Core coverage is the share of lines in `Sources/Core`, the app's logic, that they run. Windows and calls to macOS are left out of that number. The run fails if it drops below 99%: the last lines are fallbacks that no input can reach.

GitHub also draws the main screens with invented data and compares them, pixel by pixel, with the pictures in `Tests/Screens`. After a change you want, let GitHub draw the new ones, take them with `swift -O scripts/screens.swift accept`, look at them and commit them.

## License

[MIT](LICENSE).
