# Lite Android Emulator

A lightweight, headless Android 16 (API 36) emulator setup for running **Espresso, UiAutomator and Jetpack Compose**
instrumentation tests on Apple Silicon — lighter and steadier than the default Android Studio AVD.

It's not a new emulator: it's Google's emulator, tuned. The gains come from the system image, AVD hardware
config, launch flags and (next) a clean golden snapshot — all scripted so the setup is reproducible.

## Results

Measured on an Apple M5 (16 GB), emulator 37.3.10, cold boot, 30 s settle + 30 s idle sample
(`scripts/bench.sh`):

| Metric | Android Studio AVD (Play Store, 1080×2400, windowed) | `lite36` (AOSP ATD, 720×1280, headless) | Change |
|---|---|---|---|
| Cold boot → `boot_completed` | 22.3 s | **13.0 s** | −42 % |
| Host memory footprint | 3,179 MB | **1,290 MB** | −59 % |
| Idle CPU (100 % = 1 core) | 79.6 % | **7.7 %** | ~10× less |
| RAM used inside Android | 1,484 MB | **935 MB** | −37 % |
| Installed packages | 256 | **130** | −49 % |
| AVD size on disk | 4.1 GB | **583 MB** | −86 % |

Details and raw numbers: [`results/SUMMARY.md`](results/SUMMARY.md).

## What makes it light

| Layer | Choice | Why |
|---|---|---|
| System image | `system-images;android-36;aosp_atd;arm64-v8a` | ATD = *Automated Test Device*: Google's test image with no GMS/Play, no SystemUI/launcher, and many services stripped |
| Screen | 720×1280 @ 320 dpi | ~2.8× fewer pixels than a modern phone profile |
| CPU / RAM | 4 cores, 2 GB RAM, 256 MB heap | 1 core (Studio default here) pegs the CPU and causes ANRs |
| Storage | 3 GB data, no SD card | |
| Peripherals | cameras, audio, GPS, all sensors off | no idle polling |
| Input | hardware keyboard on | the soft keyboard never pops up and steals focus in tests |
| Rendering | `swiftshader_indirect`, no window, no boot animation | deterministic, works headless |

All AVD settings live in [`config/avd-overrides.ini`](config/avd-overrides.ini) and are re-applied on top of whatever
`avdmanager` generates.

## Project status — read this first

This is an early, working-but-young project. Before you clone:

| | Status |
|---|---|
| **Platform** | **macOS on Apple Silicon only.** Linux, Windows and Intel Macs are **not supported** yet: the scripts download the `mac_arm64` cmdline-tools, default to the macOS SDK path, use the arm64 image, and `bench.sh` uses macOS-only tools (`footprint`, `qemu-system-aarch64`). |
| **Tested on** | One machine: Apple M5, 16 GB, macOS 26, emulator 37.3.10, with Android Studio already installed. A fully fresh machine has **not** been tested yet. |
| **Starting the emulator** | No `start.sh` yet: copy the launch command from [Quick start](#quick-start). One-command start/stop and a golden snapshot are on the [roadmap](#roadmap). |
| **Test types** | Espresso, Compose UI tests, and UiAutomator **inside your app**. Not tests that drive the Settings app, notification shade or launcher. See [Things to know about the ATD image](#things-to-know-about-the-atd-image). |
| **License** | None yet: the code is viewable but not licensed for reuse. |

## Requirements

- macOS on Apple Silicon (uses Hypervisor.framework; check with `emulator -accel-check`)
- An Android SDK at `~/Library/Android/sdk` (or set `ANDROID_HOME`). Easiest: install Android Studio once.
- **SDK licenses.** `scripts/setup.sh` never accepts licenses on your behalf. With Android Studio installed they're
  already accepted. With cmdline-tools 23+, `sdkmanager --licenses` reports it's "no longer needed" and license
  handling moved into the new `android` CLI. How that behaves on a machine that has never accepted the licenses
  hasn't been verified yet. If `setup.sh` stops at a license prompt, read and accept it yourself, then re-run the script.
- Java 17+ (for `avdmanager`; check with `java -version`)
- ~1 GB of free disk space and ~1 GB of downloads (emulator, platform-tools, ATD image)

## Quick start

```bash
# 1. Install cmdline-tools, update emulator/platform-tools, download the ATD image, create the `lite36` AVD
scripts/setup.sh

# 2. Put the SDK tools on PATH for this shell
source env.sh

# 3. Boot headless
emulator -avd lite36 -port 5554 \
  -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect \
  -no-snapshot-load -no-snapshot-save -netfast -no-metrics &

adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 1; done

# 4. Run your tests (from your app project)
ANDROID_SERIAL=emulator-5554 ./gradlew connectedDebugAndroidTest

# 5. Stop
adb -s emulator-5554 emu kill
```

To recreate the AVD from scratch: `scripts/create-avd.sh --force`.

## Scripts

| Script | Purpose |
|---|---|
| `env.sh` | `source` it: sets `ANDROID_HOME`, `PATH`, and project defaults (`LITE_AVD`, `LITE_IMAGE`, `ANDROID_SERIAL`) |
| `scripts/setup.sh` | One-shot setup: cmdline-tools → `android sdk install` emulator, platform-tools, ATD image → create AVD |
| `scripts/install-cmdline-tools.sh` | Downloads cmdline-tools from Google's SDK repository and verifies the SHA-1 |
| `scripts/create-avd.sh [--force]` | Creates `lite36` and applies `config/avd-overrides.ini` |
| `scripts/apply-overrides.py` | Merges an overrides file into an AVD `config.ini` (`!remove` deletes a key) |
| `scripts/bench.sh <label> <avd> [flags]` | Boots an AVD, measures boot time, host memory, idle CPU, guest RAM; writes `results/<label>.txt` |
| `scripts/ui.sh on\|off\|status` | Turns app rendering on/off on the running emulator (see below) |

> cmdline-tools 23+ deprecates `sdkmanager` in favour of the new `android` CLI (`android sdk install …`,
> slash-separated package names). The scripts use the new CLI; `avdmanager` still works.

## Things to know about the ATD image

### 1. Apps don't draw pixels by default
ATD ships with `debug.hwui.drawing_enabled=0`. Your app runs and its full View/Compose tree exists, so Espresso,
UiAutomator and Compose semantics assertions work, but **the screen stays black** (the emulator window stays on the
boot logo). This saves CPU.

Turn drawing on when you want to watch the app or capture pixels (`captureToImage()`, screenshot tests,
failure screenshots, screen recording):

```bash
scripts/ui.sh on      # then restart the app; resets on reboot
```

### 2. No Settings app, no SystemUI, no launcher
Home is an empty stub activity; there's no notification shade, Quick Settings, Recents or Settings app.
Change system state from tests with shell commands instead (all verified on `lite36`):

| Need | Command (`UiDevice.executeShellCommand(...)` or `adb shell`) |
|---|---|
| Restart app | `am force-stop <pkg>` then `am start -n <pkg>/.MainActivity` |
| Process death | `am kill <pkg>` |
| Dark mode | `cmd uimode night yes\|no` |
| Font scale | `settings put system font_scale 1.3` |
| Airplane mode | `cmd connectivity airplane-mode enable\|disable` |
| Wi-Fi | `svc wifi enable\|disable` |
| Location | `cmd location set-location-enabled true\|false` |
| Permissions | `pm grant\|revoke <pkg> <permission>` |
| App language | `cmd locale set-app-locales <pkg> --locales de-DE` |
| Rotation | `settings put system accelerometer_rotation 0; settings put system user_rotation 1` |

Runtime permission dialogs still work (PermissionController is present).

**Watch out:** app code that launches `android.settings.*` intents (e.g. `ACTION_APPLICATION_DETAILS_SETTINGS`)
throws `ActivityNotFoundException` on ATD. If you ever need real system UI, use the plain
`system-images;android-36;default;arm64-v8a` image with the same overrides.

## Recommended Gradle settings (in your app)

```kotlin
android {
    defaultConfig {
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        testInstrumentationRunnerArguments["clearPackageData"] = "true"
    }
    testOptions {
        animationsDisabled = true
        execution = "ANDROIDX_TEST_ORCHESTRATOR"
    }
}

dependencies {
    androidTestUtil("androidx.test:orchestrator:<latest>")
}
```

The orchestrator runs each test in its own process and clears app data between tests, so one failing test
can't poison the next.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| Black screen / window frozen on the "android" logo, app is running | ATD drawing is off → `scripts/ui.sh on`, restart the app |
| `ActivityNotFoundException` for a settings intent | No Settings app on ATD — use shell commands (table above) |
| `emulator-5554 already running` from `bench.sh` | `adb -s emulator-5554 emu kill` |
| Two `adb` versions fighting | Use the SDK's `adb` only (`source env.sh`); close Android Studio's Device Manager while tests run |
| Snapshot won't load after an emulator update | Snapshots are tied to the emulator version + GPU mode — regenerate it |

## Roadmap

- [x] Baseline measurement of the Android Studio AVD
- [x] SDK setup scripts, ATD image, `lite36` AVD with overrides
- [ ] Golden snapshot (animations off, screen always on, dexopt done) → boot in seconds from an identical state
- [ ] `start.sh` / `stop.sh` / `wait-for-boot.sh` / `health.sh` / `run-tests.sh`
- [ ] Sample app with Espresso, UiAutomator and Compose tests
- [ ] Benchmark & tune (`host` vs `swiftshader_indirect`, 2 vs 4 cores, 1.5 vs 2 GB RAM)
- [ ] Stability soak: 20 consecutive suite runs
- [ ] Verify the setup from a fresh clone on a clean machine
- [ ] Linux support (KVM) for CI runners
- [ ] Choose a license

Full plan: [`PLAN.md`](PLAN.md).

## Project layout

```
.
├── README.md
├── PLAN.md                  design, decisions, phases
├── env.sh                   SDK paths + project defaults
├── config/
│   └── avd-overrides.ini    AVD hardware config
├── scripts/                 setup, AVD creation, benchmark, UI toggle
└── results/                 benchmark output + SUMMARY.md
```
