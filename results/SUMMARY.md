# Benchmark summary — Phase 1–3 (2026-12-01)

Host: Apple M5, 16 GB. Emulator 37.3.10. Cold boot (no snapshot), 30 s settle, 30 s idle sample.

| Metric | Baseline `Medium_Phone_API_36.1` (Play Store, windowed) | `lite36` (aosp_atd, headless) | Change |
|---|---|---|---|
| Cold boot → `boot_completed` | 22.3 s | 13.0 s | −42 % |
| Host memory footprint (qemu) | 3,179 MB | 1,290 MB | −59 % |
| Host RSS (qemu) | 4,194 MB | 3,129 MB | −25 % |
| Idle CPU (100 = 1 core) | 79.6 % | 7.7 % | ~10× less |
| Guest used RAM | 1,484 MB | 935 MB | −37 % |
| Guest packages | 256 | 130 | −49 % |
| Guest processes | 349 | 333 | |
| AVD on disk | 4.1 GB | 583 MB | −86 % |

Raw files: `baseline-cold-emu37.txt`, `lite36-cold2.txt`.
`baseline-cold.txt` was on emulator 36.3.10 (14.6 s boot, 97 % idle CPU, 1 vCPU pegged);
`lite36-cold.txt` was the very first boot (data partition init, 20.3 s) — both kept for reference.

Not measured yet: snapshot boot time (Phase 4) and test-suite duration (Phase 6).

## Verified on lite36
- 720×1280 @ 320 dpi, Android 16, `userdebug` (`adb root` works)
- Network up (ping 8.8.8.8 OK)
- Rendering: `skiagl` over emulated GLES (swiftshader_indirect)

## ATD caveat found
The ATD image has **no SystemUI and no launcher**: Home is `com.android.fakesystemapp/.launcher.EmptyHomeActivity`.
- Fine for Espresso, Compose UI tests, and UiAutomator tests inside your app.
- Breaks UiAutomator tests that open the notification shade / quick settings, use status/nav bar,
  or launch apps by tapping launcher icons.
- Fallback if needed: `system-images;android-36;default;arm64-v8a` (plain AOSP, has SystemUI + Launcher3)
  with the same overrides.

Still to apply in the golden snapshot: `show_ime_with_hard_keyboard` is currently 1.

## ATD caveat #2: apps don't draw by default
ATD sets `debug.hwui.drawing_enabled=0`. Apps run normally and their view/Compose tree is complete
(Espresso, UiAutomator, Compose semantics assertions work), but no pixels are rendered — the screen is black
and the emulator window stays on the boot logo.
- Turn on with `scripts/ui.sh on` and restart the app (resets on reboot).
- Needed for watching the app and for anything that captures pixels: `captureToImage()`,
  screenshot tests, failure screenshots, screen recording.
- Decision for Phase 4: golden snapshot with drawing off (lightest) + a `--visual` start mode that turns it on.
