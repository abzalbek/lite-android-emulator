#!/usr/bin/env bash
# (Re)create the lite AVD from the ATD image and apply config/avd-overrides.ini.
# Usage: scripts/create-avd.sh [--force]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/env.sh"

AVD_DIR="$ANDROID_AVD_HOME/$LITE_AVD.avd"

if [ -d "$AVD_DIR" ]; then
  if [ "${1:-}" != "--force" ]; then
    echo "AVD $LITE_AVD already exists (use --force to recreate)"; exit 0
  fi
  avdmanager delete avd -n "$LITE_AVD"
fi

echo "no" | avdmanager create avd -n "$LITE_AVD" -k "$LITE_IMAGE" --abi arm64-v8a --tag aosp_atd

python3 -I "$ROOT/scripts/apply-overrides.py" "$AVD_DIR/config.ini" "$ROOT/config/avd-overrides.ini"
echo "created $LITE_AVD at $AVD_DIR"
