#!/usr/bin/env bash
# Turn app rendering on/off on the running ATD emulator.
#
# ATD images ship with debug.hwui.drawing_enabled=0: apps run and have a full view/Compose
# tree (Espresso / UiAutomator / Compose semantics all work) but draw no pixels — the screen
# stays black (or frozen on the boot logo in the emulator window). This saves CPU for
# headless tests. Turn it on when you want to watch the app or your tests take screenshots
# (captureToImage, screenshot tests, failure screenshots).
#
# Usage: scripts/ui.sh on|off|status
# Not persistent across reboots (re-run after boot, or bake into the golden snapshot).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/env.sh"

case "${1:-status}" in
  on)  adb shell setprop debug.hwui.drawing_enabled 1 ;;
  off) adb shell setprop debug.hwui.drawing_enabled 0 ;;
  status) ;;
  *) echo "usage: $0 on|off|status" >&2; exit 2 ;;
esac
echo "debug.hwui.drawing_enabled=$(adb shell getprop debug.hwui.drawing_enabled | tr -d '\r')"
[ "${1:-}" = "on" ] || [ "${1:-}" = "off" ] && echo "restart the app (or relaunch from Studio) for it to take effect"
true
