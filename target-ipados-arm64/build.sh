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
import os
import plistlib
import stat
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

path = Path(sys.argv[1])
if path.is_symlink():
    raise SystemExit(f"error: privacy manifest must not be a symlink: {path}")
flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
try:
    fd = os.open(path, flags)
except OSError as exc:
    raise SystemExit(f"error: missing or unreadable privacy manifest: {path} ({exc})")
try:
    st = os.fstat(fd)
    if not stat.S_ISREG(st.st_mode) or st.st_size == 0:
        raise SystemExit(f"error: missing, non-regular, or empty privacy manifest: {path}")
    with os.fdopen(fd, "rb") as fh:
        fd = -1
        raw = fh.read()
finally:
    if fd >= 0:
        os.close(fd)
if not raw:
    raise SystemExit(f"error: empty privacy manifest: {path}")
try:
    ET.fromstring(raw)
except ET.ParseError as exc:
    raise SystemExit(f"error: invalid XML in privacy manifest: {path} ({exc})")
try:
    data = plistlib.loads(raw)
except (plistlib.InvalidFileException, ET.ParseError, ValueError) as exc:
    raise SystemExit(f"error: invalid plist in privacy manifest: {path} ({exc})")
if not isinstance(data, dict):
    raise SystemExit(f"error: privacy manifest root must be dict: {path}")
tracking = data.get("NSPrivacyTracking")
if not isinstance(tracking, bool) or tracking is not False:
    raise SystemExit("error: NSPrivacyTracking must be boolean false")
domains = data.get("NSPrivacyTrackingDomains")
if not isinstance(domains, list) or domains != []:
    raise SystemExit("error: NSPrivacyTrackingDomains must be an empty list")
collected = data.get("NSPrivacyCollectedDataTypes")
if not isinstance(collected, list) or collected != []:
    raise SystemExit("error: NSPrivacyCollectedDataTypes must be an empty list")
apis = data.get("NSPrivacyAccessedAPITypes")
if not isinstance(apis, list):
    raise SystemExit("error: NSPrivacyAccessedAPITypes must be a list")
by_type = {}
for idx, entry in enumerate(apis):
    if not isinstance(entry, dict):
        raise SystemExit(f"error: NSPrivacyAccessedAPITypes[{idx}] must be a dict")
    api_type = entry.get("NSPrivacyAccessedAPIType")
    if not isinstance(api_type, str) or not api_type:
        raise SystemExit(
            f"error: NSPrivacyAccessedAPITypes[{idx}].NSPrivacyAccessedAPIType must be a non-empty string"
        )
    if api_type in by_type:
        raise SystemExit(f"error: duplicate NSPrivacyAccessedAPIType entry: {api_type}")
    reasons = entry.get("NSPrivacyAccessedAPITypeReasons")
    if not isinstance(reasons, list):
        raise SystemExit(
            f"error: NSPrivacyAccessedAPITypeReasons for {api_type} must be a list of strings"
        )
    if not all(isinstance(reason, str) and reason for reason in reasons):
        raise SystemExit(
            f"error: NSPrivacyAccessedAPITypeReasons for {api_type} must contain only non-empty strings"
        )
    if len(reasons) != len(set(reasons)):
        raise SystemExit(f"error: duplicate NSPrivacyAccessedAPITypeReasons entry for {api_type}")
    by_type[api_type] = set(reasons)
expected = {
    "NSPrivacyAccessedAPICategoryFileTimestamp": frozenset({"C617.1", "0A2A.1"}),
    "NSPrivacyAccessedAPICategorySystemBootTime": frozenset({"35F9.1"}),
}
unexpected_types = sorted(set(by_type) - set(expected))
if unexpected_types:
    raise SystemExit(
        f"error: PrivacyInfo.xcprivacy contains unexpected API type(s): {', '.join(unexpected_types)}"
    )
missing_types = sorted(set(expected) - set(by_type))
if missing_types:
    raise SystemExit(
        f"error: PrivacyInfo.xcprivacy missing API type(s): {', '.join(missing_types)}"
    )
for api_type, expected_reasons in expected.items():
    actual_reasons = by_type[api_type]
    if actual_reasons != expected_reasons:
        missing = sorted(expected_reasons - actual_reasons)
        extra = sorted(actual_reasons - expected_reasons)
        parts = []
        if missing:
            parts.append(f"missing {', '.join(missing)}")
        if extra:
            parts.append(f"unexpected {', '.join(extra)}")
        raise SystemExit(
            f"error: PrivacyInfo.xcprivacy {api_type} reason mismatch ({'; '.join(parts)})"
        )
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
