#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

SIGNING_IDENTITY=${TAP_SEQUENCE_SIGNING_IDENTITY:-}
if [ -z "$SIGNING_IDENTITY" ]; then
  SIGNING_IDENTITY=$(security find-identity -v -p codesigning | python3 -c '
import re
import sys

for line in sys.stdin:
    if "Apple Development:" in line or "Developer ID Application:" in line:
        match = re.search(r"\"([^\"]+)\"", line)
        if match:
            print(match.group(1))
            break
')
fi

if [ -z "$SIGNING_IDENTITY" ]; then
  printf '%s\n' \
    "No stable Apple Development or Developer ID Application certificate was found." \
    "Create one in Xcode → Settings → Accounts → Manage Certificates, or set TAP_SEQUENCE_SIGNING_IDENTITY to an installed identity." >&2
  exit 1
fi

swift build -c release

APP="$ROOT/build/Tap Sequence.app"
pkill -x TapSequenceMac 2>/dev/null || true
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/TapSequenceMac "$APP/Contents/MacOS/TapSequenceMac"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --deep --sign "$SIGNING_IDENTITY" --identifier com.appakai.tapsequence.mac "$APP"
open "$APP"
