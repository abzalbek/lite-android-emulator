# Source this file:  source ./env.sh
# Puts the Android SDK tools used by this project on PATH.

export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-$HOME/.android/avd}"

export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$PATH"

# Project defaults
export LITE_AVD="${LITE_AVD:-lite36}"
export LITE_IMAGE="${LITE_IMAGE:-system-images;android-36;aosp_atd;arm64-v8a}"   # avdmanager form
export LITE_IMAGE_PKG="${LITE_IMAGE//;//}"                                       # `android sdk` form
export LITE_PORT="${LITE_PORT:-5554}"
export ANDROID_SERIAL="${ANDROID_SERIAL:-emulator-$LITE_PORT}"

# Don't let the emulator phone home / nag about updates.
export ANDROID_EMULATOR_DISABLE_METRICS=1
