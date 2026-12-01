#!/usr/bin/env bash
# Install Android cmdline-tools (sdkmanager, avdmanager) into $ANDROID_HOME/cmdline-tools/latest.
# Downloads the macOS arm64 build listed in Google's SDK repository and verifies its SHA-1.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/env.sh"

DEST="$ANDROID_HOME/cmdline-tools/latest"
if [ -x "$DEST/bin/sdkmanager" ]; then
  echo "cmdline-tools already installed: $DEST"; exit 0
fi

REPO_URL="https://dl.google.com/android/repository"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

curl -sSf "$REPO_URL/repository2-3.xml" -o "$WORK/repo.xml"

# Pick the cmdline-tools;latest mac_arm64 archive (url + sha1) from the stable channel.
read -r ZIP SHA1 < <(python3 -I - "$WORK/repo.xml" <<'EOF'
import re, sys
s = open(sys.argv[1]).read()
pkg = re.search(r'<remotePackage path="cmdline-tools;latest">(.*?)</remotePackage>', s, re.S).group(1)
for arch in re.findall(r'<archive>(.*?)</archive>', pkg, re.S):
    url = re.search(r'<url>(.*?)</url>', arch).group(1)
    if 'mac_arm64' in url:
        print(url, re.search(r'<checksum[^>]*>(.*?)</checksum>', arch).group(1))
        break
EOF
)

echo "downloading $ZIP"
mkdir -p "$WORK/dl"
curl -sSfL "$REPO_URL/$ZIP" -o "$WORK/dl/tools.zip"
echo "$SHA1  $WORK/dl/tools.zip" | shasum -a 1 -c -

mkdir -p "$WORK/unz"
unzip -q "$WORK/dl/tools.zip" -d "$WORK/unz"
mkdir -p "$ANDROID_HOME/cmdline-tools"
rm -rf "$DEST"
mv "$WORK/unz/cmdline-tools" "$DEST"
echo "installed: $DEST"
"$DEST/bin/sdkmanager" --version
