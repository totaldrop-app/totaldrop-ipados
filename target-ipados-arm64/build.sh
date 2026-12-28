#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 The TotalDrop Contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Physical iPad (aarch64-apple-ios) build unit for TotalDrop on iPadOS.
# Produces libtotaldrop_apple_mobile_bridge.a and validates Swift 6 device slice.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
RUST_TARGET="aarch64-apple-ios"

export RUSTUP_TOOLCHAIN="${RUSTUP_TOOLCHAIN:-stable}"
export IPHONEOS_DEPLOYMENT_TARGET="18.0"

echo "==> [ipados-arm64] Building Rust static library (${RUST_TARGET})"
rustup target add "${RUST_TARGET}"
cargo build \
  --manifest-path "${ROOT_DIR}/Cargo.toml" \
  --package totaldrop-apple-mobile-bridge \
  --target "${RUST_TARGET}" \
  --release \
  --locked

SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "==> [ipados-arm64] Compiling Swift 6 TotalDropIPadOS against iphoneos SDK"
swift build \
  --package-path "${ROOT_DIR}/ui-swiftui-ipados" \
  --sdk "${SDK_PATH}" \
  --triple "arm64-apple-ios18.0" \
  --configuration release

PRIVACY_MANIFEST="${SCRIPT_DIR}/PrivacyInfo.xcprivacy"
OUT_DIR="${OUT_DIR:-${ROOT_DIR}/dist/ipados-arm64}"
echo "==> [ipados-arm64] Validating and staging PrivacyInfo.xcprivacy"
python3 - "${PRIVACY_MANIFEST}" <<'PY'
import plistlib
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

path = Path(sys.argv[1])
if not path.is_file() or path.stat().st_size == 0:
    raise SystemExit(f"error: missing or empty privacy manifest: {path}")
ET.parse(path)
data = plistlib.loads(path.read_bytes())
if not isinstance(data, dict):
    raise SystemExit(f"error: privacy manifest root must be dict: {path}")
if data.get("NSPrivacyTracking") is not False:
    raise SystemExit("error: NSPrivacyTracking must be false")
if data.get("NSPrivacyTrackingDomains") != []:
    raise SystemExit("error: NSPrivacyTrackingDomains must be empty")
if data.get("NSPrivacyCollectedDataTypes") != []:
    raise SystemExit("error: NSPrivacyCollectedDataTypes must be empty")
apis = data.get("NSPrivacyAccessedAPITypes")
if not isinstance(apis, list):
    raise SystemExit("error: NSPrivacyAccessedAPITypes must be a list")
by_type = {
    entry.get("NSPrivacyAccessedAPIType"): set(entry.get("NSPrivacyAccessedAPITypeReasons", []))
    for entry in apis
    if isinstance(entry, dict)
}
expected = {
    "NSPrivacyAccessedAPICategoryFileTimestamp": {"C617.1", "0A2A.1"},
    "NSPrivacyAccessedAPICategorySystemBootTime": {"35F9.1"},
}
for api_type, reasons in expected.items():
    missing = sorted(reasons - by_type.get(api_type, set()))
    if missing:
        raise SystemExit(f"error: PrivacyInfo.xcprivacy missing {api_type} reason(s): {', '.join(missing)}")
PY
mkdir -p "${OUT_DIR}"
cp "${PRIVACY_MANIFEST}" "${OUT_DIR}/PrivacyInfo.xcprivacy"
if [[ -n "${TOTALDROP_APP_BUNDLE:-}" ]]; then
  if [[ ! -d "${TOTALDROP_APP_BUNDLE}" ]]; then
    echo "error: TOTALDROP_APP_BUNDLE is not a directory: ${TOTALDROP_APP_BUNDLE}" >&2
    exit 1
  fi
  cp "${PRIVACY_MANIFEST}" "${TOTALDROP_APP_BUNDLE}/PrivacyInfo.xcprivacy"
  if [[ ! -s "${TOTALDROP_APP_BUNDLE}/PrivacyInfo.xcprivacy" ]]; then
    echo "error: failed to copy PrivacyInfo.xcprivacy into ${TOTALDROP_APP_BUNDLE}" >&2
    exit 1
  fi
fi

echo "==> [ipados-arm64] Static library ready at ${ROOT_DIR}/target/${RUST_TARGET}/release/libtotaldrop_apple_mobile_bridge.a"
