#!/bin/bash
# Takes the pictures in docs/images from a Debug build with made-up data. It covers part of the screen for under a minute.
#   ./scripts/screenshots.sh
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$PWD/docs/images"; mkdir -p "$OUT"
T=$(mktemp -d); APP=""; BACK=""
trap 'kill $APP $BACK 2>/dev/null || true; rm -rf "$T"' EXIT
xcodegen generate --quiet
xcodebuild -project Mensola.xcodeproj -scheme Mensola -configuration Debug -derivedDataPath build -quiet build
swiftc -o "$T/backdrop" scripts/backdrop.swift; swiftc -o "$T/send" scripts/debug-send.swift
mkdir "$T/data"
python3 - "$T/data/state.json" <<'P'
import json, sys
from datetime import date, timedelta
n = 0
def w(type, cfg=None, size=None):
    global n; n += 1
    return {"id": f"w{n}", "type": type, "cfg": cfg or {}, **({"size": size} if size else {})}
def app(p, name): return {"kind": "path", "target": p, "name": name}
apps = [app("/System/Library/CoreServices/Finder.app", "Finder"), app("/System/Applications/Notes.app", "Notes"), app("/System/Applications/Calendar.app", "Calendar"), app("/System/Applications/Maps.app", "Maps")]
state = {"version": 1, "theme": "dark", "size": 1, "edge": "top", "align": "center", "display": "primary", "fullscreenHide": False, "active": "main", "profiles": [
    {"id": "main", "name": "Main", "widgets": [w("clock"), w("weather", {"city": "Kyoto", "lat": 35.01, "lon": 135.77}), w("launcher", {"items": apps}), w("todos"), w("ghinbox"), w("water"), w("system"), w("countdown", {"label": "Launch", "date": str(date.today() + timedelta(days=21))}), w("github", {"repo": "swiftlang/swift"})]}],
    "data": {"note": "", "todos": [{"id": "a", "text": "Water the plants", "done": False}, {"id": "b", "text": "Book the train", "done": False}, {"id": "c", "text": "Call the framer", "done": True}],
             "water": {"day": str(date.today()), "glasses": 5, "goal": 8, "every": 0, "last": 0}}}
json.dump(state, open(sys.argv[1], "w"))
P
read -r SW <<< "$(osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSScreen.screens.js[0].frame.size.width')"
W=1240; X=$(( (${SW%.*} - W) / 2 )); Y=44
MENSOLA_DATA="$T/data" build/Build/Products/Debug/Mensola.app/Contents/MacOS/Mensola >/dev/null 2>&1 & APP=$!
"$T/backdrop" $X 30 $W 660 & BACK=$!
sleep 6; "$T/send" sample; sleep 5
shot() { screencapture -x -R"$X,$Y,$W,$2" "$OUT/$1.png"; }
"$T/send" card weather; sleep 2; shot weather 470
"$T/send" card ghinbox; sleep 2; shot github 600
"$T/send" close; sleep 1
for t in dark light vivid; do "$T/send" theme $t; sleep 1.5; shot "bar-$t" 112; done
"$T/send" theme dark; sleep 1.5; "$T/send" card todos; sleep 2; shot todos 420; "$T/send" close
"$T/send" settings Widgets; sleep 2.5
ID=$(swift - "$APP" <<'S'
import CoreGraphics
import Foundation
let pid = Int(CommandLine.arguments.last!)!
for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]] where w["kCGWindowOwnerPID"] as? Int == pid && w["kCGWindowLayer"] as? Int == 0 { print(w["kCGWindowNumber"]!); break }
S
)
[ -n "$ID" ] && screencapture -x -l "$ID" "$OUT/settings.png"
echo "Saved in docs/images. Look at every picture before you commit it."
