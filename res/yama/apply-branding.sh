#!/usr/bin/env bash
# YamaConnector branding + built-in server config, applied at build time so the
# tree stays close to upstream RustDesk for easy merging.
set -euo pipefail
APP_NAME="${YAMA_APP_NAME:-YamaConnector}"
BUNDLE_ID="${YAMA_BUNDLE_ID:-com.yamaconnector.app}"
CFG=libs/hbb_common/src/config.rs

# 1. App name (config dirs, service names, window titles derive from APP_NAME)
sed -i.bak -E "s/(APP_NAME: RwLock<String> = RwLock::new\(\")RustDesk(\")/\1${APP_NAME}\2/" "$CFG"
grep -q "RwLock::new(\"${APP_NAME}\".to_owned())" "$CFG" || { echo "APP_NAME patch failed"; exit 1; }

# 2. Built-in rendezvous server + public key (repository variables)
if [ -n "${YAMA_RENDEZVOUS_SERVER:-}" ]; then
  sed -i.bak -E "s|^pub const RENDEZVOUS_SERVERS: &\[&str\] = &\[.*\];|pub const RENDEZVOUS_SERVERS: \&[\&str] = \&[\"${YAMA_RENDEZVOUS_SERVER}\"];|" "$CFG"
  grep -q "\"${YAMA_RENDEZVOUS_SERVER}\"" "$CFG" || { echo "server patch failed"; exit 1; }
fi
if [ -n "${YAMA_RS_PUB_KEY:-}" ]; then
  sed -i.bak -E "s|^pub const RS_PUB_KEY: &str = \".*\";|pub const RS_PUB_KEY: \&str = \"${YAMA_RS_PUB_KEY}\";|" "$CFG"
  grep -q "\"${YAMA_RS_PUB_KEY}\"" "$CFG" || { echo "key patch failed"; exit 1; }
fi
rm -f "$CFG.bak"

# 3. macOS bundle name and identifier
XC=flutter/macos/Runner/Configs/AppInfo.xcconfig
sed -i.bak -E "s/^PRODUCT_NAME = .*/PRODUCT_NAME = ${APP_NAME}/; s/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = ${BUNDLE_ID}/" "$XC"
rm -f "$XC.bak"

# 4. build.py copies the service binary into the .app by name
sed -i.bak "s|Release/RustDesk.app/Contents/MacOS/|Release/${APP_NAME}.app/Contents/MacOS/|" build.py
rm -f build.py.bak

echo "Branding applied: ${APP_NAME} (${BUNDLE_ID}), server=${YAMA_RENDEZVOUS_SERVER:-<upstream default>}"

# 5. Cross-compile on an Intel runner (arm64 macOS runners are not available to this account).
#    YAMA_CARGO_TARGET=aarch64-apple-darwin builds Rust for arm64, puts the outputs where
#    Xcode expects them (target/release) and tells Xcode to build arm64 only.
if [ -n "${YAMA_CARGO_TARGET:-}" ]; then
python3 - "$YAMA_CARGO_TARGET" <<'PY'
import sys, re
t = sys.argv[1]
s = open('build.py').read()
old_cargo = "f'MACOSX_DEPLOYMENT_TARGET=10.14 cargo build --locked --features {features} --release')"
assert old_cargo in s, 'cargo line not found'
s = s.replace(old_cargo, old_cargo[:-2] + f" --target {t}')\n        system2('mkdir -p target/release && cp -f target/{t}/release/liblibrustdesk.dylib target/{t}/release/service target/release/')", 1)
old_arch = "mac_arch = 'arm64' if platform.machine().lower() in ('arm64', 'aarch64') else 'x86_64'"
assert old_arch in s, 'arch line not found'
s = s.replace(old_arch, "mac_arch = 'arm64'", 1)
s = s.replace('FLUTTER_XCODE_ONLY_ACTIVE_ARCH=YES', 'FLUTTER_XCODE_ONLY_ACTIVE_ARCH=NO', 1)
open('build.py', 'w').write(s)
PY
  # vcpkg.json installs ffmpeg as a *host* dependency on macOS (host == target natively).
  # When cross-compiling, ffmpeg must be built for the target triplet instead.
  python3 - <<'PY'
s = open('vcpkg.json').read()
a = '"platform": "((windows | (linux & !arm32) | osx) & static)"'
b = '"platform": "((android | ios | (linux & arm32)) & static)"'
assert a in s and b in s, 'vcpkg.json ffmpeg platforms not found'
s = s.replace(a, '"platform": "((windows | (linux & !arm32)) & static)"', 1)
s = s.replace(b, '"platform": "((android | ios | osx | (linux & arm32)) & static)"', 1)
open('vcpkg.json', 'w').write(s)
PY
  echo "Cross build for $YAMA_CARGO_TARGET enabled"
fi
