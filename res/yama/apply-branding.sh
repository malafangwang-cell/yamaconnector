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
