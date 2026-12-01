# Lite Android Emulator for Test Automation — Project Plan

## Goal
A single, headless, fast-booting, reproducible Android 16 (API 36) emulator on this Mac,
tuned for Espresso / UiAutomator / Jetpack Compose instrumentation tests — lighter and more
stable than the default Android Studio AVD.

## Inputs (decided)
| Item | Value |
|---|---|
| Host | Apple M5, 10 cores, 16 GB RAM, macOS 26 (arm64 → Hypervisor.framework acceleration) |
| Google services | Not needed → pure AOSP |
| Test stack | Espresso, UiAutomator, Compose UI tests (Gradle `connectedAndroidTest`) |
| Instances | 1, on this Mac |
| Android version | 16 / API 36 |

## Key decision: base image
We don't write an emulator from scratch. On Apple Silicon the only realistic engine is Google's
QEMU-based Android Emulator; the gains come from **image choice + AVD config + launch flags +
guest tuning + snapshot strategy**.

Alternatives rejected: Redroid/Waydroid/Cuttlefish (Linux-kernel/KVM only, would need a Linux VM
on macOS → heavier), Genymotion (paid, not lighter).

**Chosen image: `system-images;android-36;aosp_atd;arm64-v8a` (679 MB download)**
- ATD = *Automated Test Device*: Google's image built for headless instrumented tests —
  most system apps and background services stripped, software rendering friendly.
- vs current AVD `android-36.1;google_apis_playstore` (Play Store, GMS, not rootable, heavy).
- `android-37.0;aosp_atd` also exists for when you want to move up.

## Current vs target configuration

| Setting | Current `Medium_Phone` | Lite AVD | Why |
|---|---|---|---|
| Image | google_apis_playstore 36.1 | **aosp_atd 36** | no GMS / Play, stripped services |
| Screen | 1080×2400 @420 | **720×1280 @320** | ~2.8× fewer pixels → less RAM/GPU, faster screenshots |
| RAM (`hw.ramSize`) | 2048 | **2048** (try 1536 in tuning) | API 36 is unstable below ~1.5 GB |
| VM heap | 336 | **256** | |
| CPU cores | 1 (!) | **4** (try 2 in tuning) | 1 core causes ANRs/slow boot; 4 is a sweet spot on M5 |
| Data partition | 6G | **3G** | enough for app + test APK + dexopt |
| SD card | 512M | **none** | |
| Cameras | virtualscene / emulated | **none** | virtualscene is very expensive |
| Audio in/out | on | **off** | |
| GPS, gyro, magnetic, light, pressure, proximity | on | **off** | sensor polling = idle CPU |
| HW keyboard | yes | **yes** | soft keyboard never pops up → fewer flaky Espresso typing tests |
| Device frame / skin | on | **off** | |
| GPU | auto | **swiftshader_indirect** (benchmark vs `host`) | deterministic, works headless; snapshots tied to GPU mode |
| Window | yes | **`-no-window`** (optional `--window` debug mode) | |
| Boot | quick-boot, saves on exit | **golden snapshot, `-no-snapshot-save`** | every run starts from identical clean state |

## Launch command (target)
```
emulator -avd lite36 -port 5554 \
  -no-window -no-audio -no-boot-anim \
  -gpu swiftshader_indirect \
  -snapshot golden -no-snapshot-save \
  -camera-back none -camera-front none \
  -cores 4 -memory 2048 -netfast \
  -no-metrics -delay-adb
```
`-port 5554` pins the serial to `emulator-5554` so scripts and Gradle always target it.

## Guest tuning (baked into the golden snapshot)
Applied once over adb after a cold boot, then snapshot saved:
- Animations off: `window_animation_scale`, `transition_animation_scale`, `animator_duration_scale` = 0
- Screen always on: `svc power stayon true`, max `screen_off_timeout`, no lock screen
- `show_ime_with_hard_keyboard 0`, `spell_checker_enabled 0`, autofill service off
- `long_press_timeout 1500` (stops slow clicks registering as long presses)
- Package verifier off for adb installs (`verifier_verify_adb_installs 0`, `package_verifier_enable 0`)
- Run `cmd package bg-dexopt-job` and wait for idle **before** snapshotting, so no background
  dexopt eats CPU during tests
- Disable any leftover non-essential packages found by `pm list packages` (keep launcher/SystemUI)

## Gradle side (for your app projects)
- `testOptions { animationsDisabled = true; execution = "ANDROIDX_TEST_ORCHESTRATOR" }`
  + `testInstrumentationRunnerArguments["clearPackageData"] = "true"` → each test isolated
- Target the device with `ANDROID_SERIAL=emulator-5554 ./gradlew connectedDebugAndroidTest`
- Optional: Gradle Managed Device config (`systemImageSource = "aosp-atd"`, apiLevel 36)
  as a comparison/fallback

## Project layout
```
Android_Emulator/
  PLAN.md
  README.md                 usage
  env.sh                    ANDROID_HOME, PATH
  config/
    avd-overrides.ini       config.ini values from the table above
    emulator.flags          launch flags
    guest-settings.sh       adb tweaks for the golden snapshot
  scripts/
    setup.sh                install cmdline-tools, ATD image, update emulator; create AVD
    make-golden.sh          cold boot → guest tweaks → dexopt → save "golden" snapshot
    start.sh                headless boot from golden (+ --window debug mode)
    wait-for-boot.sh        sys.boot_completed + bootanim stopped + package manager ready
    stop.sh / reset.sh      clean kill (adb emu kill), regenerate golden
    health.sh               detect offline/hung emulator → restart from snapshot
    run-tests.sh            start → wait → gradle connected tests → collect logcat → stop
    bench.sh                boot time, qemu RSS, idle CPU, test duration
  sample-app/               tiny app + Espresso, UiAutomator, Compose tests to validate setup
  results/                  benchmark output (baseline vs lite)
```

## Phases
1. **Baseline** — measure the current `Medium_Phone` AVD: cold/quick boot time, qemu RSS, idle CPU,
   sample-test duration. This is what "lighter" will be proven against.
2. **SDK setup** — install `cmdline-tools` (missing today), put `adb`/`emulator`/`sdkmanager` on PATH,
   update emulator, download `aosp_atd` API 36 image. Check `emulator -accel-check` (HVF).
3. **Create AVD `lite36`** with `avdmanager`, then apply `avd-overrides.ini`.
4. **Golden snapshot** — `make-golden.sh`.
5. **Run tooling** — `start.sh`, `wait-for-boot.sh`, `stop.sh`, `health.sh`, `run-tests.sh`.
6. **Sample app & tests** — Espresso + UiAutomator + Compose tests to validate.
7. **Benchmark & tune** — compare against baseline; try `host` vs `swiftshader_indirect`,
   2 vs 4 cores, 1536 vs 2048 MB RAM; keep the lightest config that passes.
8. **Stability soak** — run the suite 20× from snapshot; count flakes, ANRs, emulator crashes.

## Success criteria (targets to verify in Phase 7 — not measured yet)
- Snapshot boot to `boot_completed` in **< 10 s** (vs tens of seconds cold)
- qemu resident memory clearly below baseline (aim ≲ 2 GB)
- Idle CPU near zero after boot
- 20/20 clean suite runs, identical starting state every run

## Progress
- [x] Phase 1 baseline, Phase 2 SDK setup, Phase 3 `lite36` AVD — results in `results/SUMMARY.md`
- [ ] Phase 4 golden snapshot … Phase 8 soak

## Risks / notes
- **Decided (2026-12-01): ATD only.** ATD has no Settings app, SystemUI or launcher (stub home app).
  Tests change system state via shell commands (`UiDevice.executeShellCommand`: `cmd uimode`, `settings put`,
  `cmd connectivity airplane-mode`, `svc wifi`, `cmd location`, `pm grant/revoke`, `cmd locale set-app-locales`,
  `am force-stop`/`am kill` + `am start`) instead of navigating Settings UI. App code that fires
  `android.settings.*` intents gets `ActivityNotFoundException` here. Fallback if ever needed: the `default` image.
- **ATD draws nothing by default** (`debug.hwui.drawing_enabled=0`) → `scripts/ui.sh on` for visual/screenshot work.
- cmdline-tools 23 deprecates `sdkmanager` → scripts use `android sdk install` (slash package names);
  `avdmanager` still works.
- **Snapshots are tied to emulator version + GPU mode** → pin the emulator version, regenerate
  golden after any emulator update (`reset.sh`).
- Software rendering (swiftshader) can slow heavy Compose screens → that's why Phase 7 benchmarks `host`.
- Only one adb server: close Android Studio's Device Manager while tests run, or share the same SDK's adb.
- Java on this machine is OpenJDK 27; `sdkmanager` needs 17+, so it should work — fall back to a JDK 17/21
  if it complains.
