# Mensola for Windows

The Windows version, in beta. It needs Windows 11.

**What has been tested:** GitHub's Windows machine (Windows Server 2025, one display at 100%) builds it on every change and uses it like a person. It measures that a maximised Notepad stops next to the bar and gets the space back when Mensola quits or crashes. It watches the clock pass a minute, runs a focus session, writes a note, ticks off a task, drags tiles and files, picks a colour, adds a private widget, switches profiles, controls a stand-in music player, reads a number and a calendar from a local address, and changes the settings.

**What hasn't:** nobody has used it on a real PC. These are untested: several displays, scaling above 100%, the glass of the bar, sleep, a battery, real music players, virtual desktops, high contrast and screen readers. So are the messages at the end of a focus session and for water, the volume and the other quick controls, *Open when I sign in*, real weather and exchange rates, and signing in to GitHub or Supabase. The Arm build has never been started.

## Install

1. Download [x64 or Arm64](https://github.com/orlifera/mensola/releases), from the newest release named *Mensola for Windows*, and unzip it where you want to keep it.
2. Open `Mensola.exe`. It isn't signed, so Windows may warn: **More info**, then **Run anyway**.
3. The bar appears above the taskbar. Right-click it for its menu and the settings. The same menu is under the icon next to the clock, perhaps behind the **^**.

To remove it, switch off *Open when I sign in*, disconnect GitHub and Supabase in the settings, quit it, and delete its folder and `%APPDATA%\Mensola`.

## How it differs from the Mac app

| Mac | Windows |
|---|---|
| Liquid Glass, or the classic blur | The acrylic of Windows. With transparency effects off, a plain colour |
| Windows can go under the bar, unless Rectangle leaves a gap | Mensola keeps the space free, as the taskbar does. Switch it off under *Position* |
| Control + Option + M | Control + Alt + M |
| Now playing controls Spotify and Music | It controls almost any player that Windows knows about, with its cover |
| Most used counts Mac apps | It counts the program in front, and only while you are at the PC |
| Dark mode, in the quick controls | Light or dark for Windows and its apps |
| Screenshots by macOS | Screenshots with the Snipping Tool |
| Every time zone | The time zones that Windows knows, which is nearly all |
| Sign-ins are in the keychain | They are in the Credential Manager |
| Private widget codes | The same codes. Common icons have a match, others show a lock |

All 22 widgets are there. Two things aren't: the gap for Rectangle, because the space is kept free anyway, and the import of a `mensola.json` from the first Mac version.

*Screen off* can put some laptops to sleep, because Windows treats the two as one there.

Everything you keep is in `%APPDATA%\Mensola\state.json`, and problems are written to `log.txt` next to it. [Lanterna](https://github.com/orlifera/lanterna) reads the focus timer from there. The network is only used by the widgets that need it, as on the Mac.

## Build it

Needs the .NET 10 SDK, on Windows, macOS or Linux.

    dotnet test windows/tests/Core.Tests
    scripts/build-windows.sh            # or: scripts/build-windows.sh win-arm64

`windows/src/Core` has the logic, `windows/src/App` the app, and `windows/src/Kit` what it shares with my other apps for Windows. `windows/tests/live/live.ps1` is the test on a real desktop. A tag like `windows-v0.1.0` makes a pre-release.
