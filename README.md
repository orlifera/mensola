# Mensola

A second dock for the Mac: small live widgets in a bar at the edge of your screen. A native Swift app for macOS 14 and later, Apple silicon and Intel, with Liquid Glass on macOS 26 and later. An original app with its own name, design and code.

## Install or update

Paste this in Terminal. It downloads the latest release for your Mac, replaces the app in Applications and reopens it:

    curl -fsSL https://raw.githubusercontent.com/orlifera/mensola/main/scripts/update.sh | bash

While the repository is private, use the GitHub CLI instead (`brew install gh`, then `gh auth login` once):

    gh api repos/orlifera/mensola/contents/scripts/update.sh -H "Accept: application/vnd.github.raw" | bash

From a clone it is just `./scripts/update.sh`.

To install by hand, download `Mensola-arm64.zip` (Apple silicon) or `Mensola-x64.zip` (Intel) from Releases, drag Mensola into Applications, open it, then allow it in System Settings > Privacy & Security > **Open Anyway**. The app is not notarized by Apple.

Control + Option + M shows or hides the bar. Settings and Quit are in the menu bar icon.

macOS asks for permission when you first use the player controls, dark mode or screenshots.

## Release a new version

    git tag v2.0.1 && git push && git push --tags

GitHub takes the version from the tag, builds the universal app and attaches it to a new release under both names, so the update command works on every Mac.

## Supabase and Parkito widgets

Open Settings > Supabase and sign in with the project address, the publishable key and your own email and password. The widgets read through row level security, so they show only what your account may see. The password is never stored. The session is kept in the macOS keychain. After an update macOS may ask once whether Mensola can use it, because the app is not signed with a Developer ID: choose Always Allow.

The Parkito widget shows support tickets and reservations. It reads `pkt_support_tickets`, `pkt_reservations`, `pkt_refunds` and `srv_reservations`. Its queries are `Parkito.groups` in `Sources/Core/Supabase.swift`.

## Keep windows clear of the bar

macOS has no way for an app to reserve screen space. If you use Rectangle, Settings > Position > Room for the bar sets the gap you choose, or keeps it matched to the bar's size, and restarts Rectangle. By hand, for a bar at the bottom at Medium size:

    defaults write com.knollsoft.Rectangle screenEdgeGapBottom -int 102

## Work on it

    brew install xcodegen
    xcodegen                     # makes Mensola.xcodeproj, which is not in git
    open Mensola.xcodeproj
    ./scripts/build.sh           # universal release build and zips in ./dist
    ./scripts/install.sh         # build and install on this Mac, signed with your own certificate if you have one

Set `MENSOLA_DATA=/some/folder` to run against other data than your own. Debug builds then also accept commands from scripts, see `Sources/App/DebugDriver.swift`.

- `Sources/Core`: saved data, parsers, network and Supabase. No interface code, covered by `Tests`.
- `Sources/Bar`: the panels, placement, slide-away, tiles and cards.
- `Sources/Widgets`: each widget has a `face` (the tile) and a `card`. Add a `WidgetInfo` to `Widgets.all` and it shows up in Settings.
- `Sources/Services`: system readings, clipboard, player, timers.

The first version, made with Electron, is on the `electron` branch.

## Share it without the warning

You need an Apple Developer account. Sign `dist/Mensola.app` with your Developer ID, then:

    ditto -c -k --keepParent dist/Mensola.app Mensola.zip
    xcrun notarytool submit Mensola.zip --keychain-profile YOUR_PROFILE --wait
    xcrun stapler staple dist/Mensola.app

Zip the app again after stapling, then send that file.

## Data

Settings, tasks and notes are in `~/Library/Application Support/Mensola/state.json`. On its first start the native app copies them from the `mensola.json` of version 1 and leaves that file as it was. Clipboard history is never written to disk.
Weather: Open-Meteo. Exchange rates: Frankfurter.
