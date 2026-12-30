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
python3 "${ROOT_DIR}/tools/verify-apple-plists.py" --target-dir "$(dirname "${PRIVACY_MANIFEST}")"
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
