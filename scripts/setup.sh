#!/usr/bin/env bash
# One-shot setup: cmdline-tools, emulator + platform-tools, ATD image, lite AVD.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/env.sh"

"$ROOT/scripts/install-cmdline-tools.sh"

# cmdline-tools 23+ deprecates sdkmanager in favour of `android sdk` (slash-separated names).
# Licenses already accepted in Android Studio live in $ANDROID_HOME/licenses.
android sdk install platform-tools emulator "$LITE_IMAGE_PKG"

emulator -version | head -1
"$ROOT/scripts/create-avd.sh" "$@"
