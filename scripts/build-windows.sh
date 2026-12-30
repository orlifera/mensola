#!/usr/bin/env bash
# Builds Mensola for Windows, on Windows, macOS or Linux. Needs the .NET 10 SDK.
#   scripts/build-windows.sh              # build/windows/Mensola-win-x64.zip
#   scripts/build-windows.sh win-arm64
set -euo pipefail
cd "$(dirname "$0")/.."
RID="${1:-win-x64}"; OUT="build/windows/$RID/Mensola"
rm -rf "build/windows/$RID" "build/windows/Mensola-$RID.zip"
dotnet publish windows/src/App/Mensola.csproj -c Release -r "$RID" --self-contained true -p:PublishSingleFile=true \
  -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true -p:DebugType=none -o "$OUT" -v quiet --nologo
cd "build/windows/$RID"
if command -v zip >/dev/null; then zip -qr "../Mensola-$RID.zip" Mensola; else powershell -NoProfile -Command "Compress-Archive Mensola ../Mensola-$RID.zip"; fi
ls -l "../Mensola-$RID.zip"
