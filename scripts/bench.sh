#!/usr/bin/env bash
# Boot an AVD, measure boot time + host resource usage, then shut it down.
#
# Usage: scripts/bench.sh <label> <avd-name> [extra emulator flags...]
# Example:
#   scripts/bench.sh baseline-cold Medium_Phone_API_36.1 -read-only -no-snapshot-load
#
# Writes results/<label>.txt
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/env.sh"

LABEL="$1"; AVD="$2"; shift 2
PORT="${BENCH_PORT:-5554}"
SERIAL="emulator-$PORT"
SETTLE="${BENCH_SETTLE:-30}"      # seconds to let the system settle after boot
SAMPLE="${BENCH_SAMPLE:-30}"      # seconds to measure idle CPU
TIMEOUT="${BENCH_TIMEOUT:-300}"

mkdir -p "$ROOT/results"
OUT="$ROOT/results/$LABEL.txt"
LOG="$ROOT/results/$LABEL.emulator.log"

if adb devices | grep -q "^$SERIAL"; then
  echo "error: $SERIAL already running; stop it first" >&2; exit 1
fi

cpu_seconds() { # cumulative CPU time of a pid, in seconds (ps prints [[dd-]hh:]mm:ss.xx)
  ps -o time= -p "$1" | awk '{
    n=split($1,a,/[-:]/); s=0;
    if (n==2) s=a[1]*60+a[2];
    else if (n==3) s=a[1]*3600+a[2]*60+a[3];
    else s=a[1]*86400+a[2]*3600+a[3]*60+a[4];
    printf "%.2f", s }'
}

echo "[$LABEL] starting $AVD with: $*"
T0=$(python3 -c 'import time;print(time.time())')
emulator -avd "$AVD" -port "$PORT" "$@" >"$LOG" 2>&1 &
EMU_PID=$!

# wait for device to appear and finish booting
adb -s "$SERIAL" wait-for-device
until [ "$(adb -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do
  sleep 0.5
  NOW=$(python3 -c 'import time;print(time.time())')
  if python3 -c "import sys; sys.exit(0 if $NOW-$T0 > $TIMEOUT else 1)"; then
    echo "error: boot timeout" >&2; kill "$EMU_PID" || true; exit 1
  fi
done
T1=$(python3 -c 'import time;print(time.time())')
BOOT=$(python3 -c "print(round($T1-$T0,1))")
echo "[$LABEL] boot_completed after ${BOOT}s"

QEMU_PID=$(pgrep -f "qemu-system-aarch64.*$AVD" | head -1 || true)
[ -z "$QEMU_PID" ] && QEMU_PID=$(pgrep -f qemu-system-aarch64 | head -1)

echo "[$LABEL] settling ${SETTLE}s..."
sleep "$SETTLE"

C0=$(cpu_seconds "$QEMU_PID"); sleep "$SAMPLE"; C1=$(cpu_seconds "$QEMU_PID")
IDLE_CPU=$(python3 -c "print(round(($C1-$C0)/$SAMPLE*100,1))")
RSS_MB=$(( $(ps -o rss= -p "$QEMU_PID") / 1024 ))
FOOTPRINT=$(footprint -p "$QEMU_PID" 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]* [KMG]B\).*/\1/p' | head -1 || true)
GUEST_USED=$(adb -s "$SERIAL" shell dumpsys meminfo 2>/dev/null | awk '/Used RAM:/ {print $3; exit}' | tr -d '\r')
GUEST_PROCS=$(adb -s "$SERIAL" shell ps -A 2>/dev/null | tail -n +2 | wc -l | tr -d ' ')
GUEST_PKGS=$(adb -s "$SERIAL" shell pm list packages 2>/dev/null | wc -l | tr -d ' ')
AVD_PATH=$(sed -n 's/^path=//p' "$ANDROID_AVD_HOME/$AVD.ini" 2>/dev/null)
AVD_DISK=$(du -sh "${AVD_PATH:-$ANDROID_AVD_HOME/$AVD.avd}" 2>/dev/null | cut -f1 || echo "?")

adb -s "$SERIAL" emu kill >/dev/null 2>&1 || true
wait "$EMU_PID" 2>/dev/null || true

cat >"$OUT" <<EOF
label:              $LABEL
avd:                $AVD
flags:              $*
date:               $(date '+%Y-%m-%d %H:%M:%S')
boot_seconds:       $BOOT
host_rss_mb:        $RSS_MB
host_footprint:     ${FOOTPRINT:-n/a}
idle_cpu_percent:   $IDLE_CPU   (100 = one full core, avg over ${SAMPLE}s after ${SETTLE}s settle)
guest_used_ram:     ${GUEST_USED:-n/a}
guest_processes:    $GUEST_PROCS
guest_packages:     $GUEST_PKGS
avd_disk:           $AVD_DISK
EOF
cat "$OUT"
