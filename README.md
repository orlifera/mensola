# Mensola

A second dock for the Mac: small live widgets standing on a shelf at the edge of your screen. An original app with its own name, design and code.

## Install or update

Paste this in Terminal. It downloads the latest release for your Mac, replaces the app in Applications and reopens it:

    curl -fsSL https://raw.githubusercontent.com/orlifera/mensola/main/scripts/update.sh | bash

While the repository is private, use the GitHub CLI instead (`brew install gh`, then `gh auth login` once):

    gh api repos/orlifera/mensola/contents/scripts/update.sh -H "Accept: application/vnd.github.raw" | bash

From a clone it is just `./scripts/update.sh`.

To install by hand, download `Mensola-arm64.zip` (Apple silicon) or `Mensola-x64.zip` (Intel) from Releases, drag Mensola into Applications, open it, then allow it in System Settings > Privacy & Security > **Open Anyway**. The app is not notarized by Apple.

Control + Option + M shows or hides the shelf. Settings and Quit are in the menu bar icon.

macOS asks for permission when you first use the player controls, dark mode or screenshots.

## Release a new version

    npm run release      # bumps the version, tags it and pushes

GitHub then builds both Mac versions and attaches them to a new release. Run the update command to get it.

## Supabase and Parkito widgets

Open Settings > Supabase and sign in with the project address, the publishable key and your own email and password. The widgets read through row level security, so they show only what your account may see. The password is never stored. The session is kept encrypted with the macOS keychain.

The Parkito widget shows support tickets and reservations. It reads `pkt_support_tickets`, `pkt_reservations`, `pkt_refunds` and `srv_reservations`. Its queries are the `CRM` list in `src/ui/widgets.js`.

## Work on it

    npm install
    npm start        # run it
    npm test
    npm run build    # makes both Mac builds in ./out

Widgets live in `src/ui/widgets.js`. Each one has a `face` (the tile) and a `pop` (the card). Add an entry and it shows up in Settings.

## Share it without the warning

You need an Apple Developer account. On a Mac:

    SIGN_ID="Developer ID Application: Your Name (TEAMID)" npm run build
    ditto -c -k --keepParent out/Mensola-darwin-arm64/Mensola.app Mensola.zip
    xcrun notarytool submit Mensola.zip --keychain-profile YOUR_PROFILE --wait
    xcrun stapler staple out/Mensola-darwin-arm64/Mensola.app

Zip the app again after stapling, then send that file.

## Data

Settings, tasks and notes are in `~/Library/Application Support/Mensola/mensola.json`. Clipboard history is never written to disk.
Weather: Open-Meteo. Exchange rates: Frankfurter.
