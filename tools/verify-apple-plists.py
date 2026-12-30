#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The TotalDrop Contributors
# SPDX-License-Identifier: GPL-3.0-or-later

"""Validate iPadOS PrivacyInfo.xcprivacy, Info.plist, and 35-locale InfoPlist.xcstrings."""

from __future__ import annotations

import argparse
import json
import os
import plistlib
import stat
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXPECTED_REASONS: dict[str, frozenset[str]] = {
    "NSPrivacyAccessedAPICategoryFileTimestamp": frozenset({"C617.1", "3B52.1"}),
    "NSPrivacyAccessedAPICategorySystemBootTime": frozenset({"35F9.1"}),
}
REQUIRED_ORIENTATIONS = (
    "UIInterfaceOrientationPortrait",
    "UIInterfaceOrientationPortraitUpsideDown",
    "UIInterfaceOrientationLandscapeLeft",
    "UIInterfaceOrientationLandscapeRight",
)


def _read_regular_bytes(path: Path, label: str) -> bytes:
    if path.is_symlink():
        raise ValueError(f"{label} must not be a symlink: {path}")
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    try:
        fd = os.open(path, flags)
    except OSError as exc:
        raise ValueError(f"missing or unreadable {label}: {path} ({exc})") from exc
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_size == 0:
            raise ValueError(f"missing, non-regular, or empty {label}: {path}")
        with os.fdopen(fd, "rb") as fh:
            fd = -1
            raw = fh.read()
    finally:
        if fd >= 0:
            os.close(fd)
    if not raw:
        raise ValueError(f"empty {label}: {path}")
    return raw


def _load_plist(path: Path, label: str) -> dict:
    raw = _read_regular_bytes(path, label)
    try:
        ET.fromstring(raw)
    except ET.ParseError as exc:
        raise ValueError(f"invalid XML in {label}: {path} ({exc})") from exc
    try:
        data = plistlib.loads(raw)
    except (plistlib.InvalidFileException, ET.ParseError, ValueError) as exc:
        raise ValueError(f"invalid plist in {label}: {path} ({exc})") from exc
    if not isinstance(data, dict):
        raise ValueError(f"{label} root must be dict: {path}")
    return data


def validate_privacy_manifest(path: Path) -> None:
    data = _load_plist(path, "privacy manifest")
    tracking = data.get("NSPrivacyTracking")
    if not isinstance(tracking, bool) or tracking is not False:
        raise ValueError("NSPrivacyTracking must be boolean false")
    domains = data.get("NSPrivacyTrackingDomains")
    if not isinstance(domains, list) or domains != []:
        raise ValueError("NSPrivacyTrackingDomains must be an empty list")
    collected = data.get("NSPrivacyCollectedDataTypes")
    if not isinstance(collected, list) or collected != []:
        raise ValueError("NSPrivacyCollectedDataTypes must be an empty list")
    apis = data.get("NSPrivacyAccessedAPITypes")
    if not isinstance(apis, list):
        raise ValueError("NSPrivacyAccessedAPITypes must be a list")

    by_type: dict[str, set[str]] = {}
    for idx, entry in enumerate(apis):
        if not isinstance(entry, dict):
            raise ValueError(f"NSPrivacyAccessedAPITypes[{idx}] must be a dict")
        api_type = entry.get("NSPrivacyAccessedAPIType")
        if not isinstance(api_type, str) or not api_type:
            raise ValueError(
                f"NSPrivacyAccessedAPITypes[{idx}].NSPrivacyAccessedAPIType must be a non-empty string"
            )
        if api_type in by_type:
            raise ValueError(f"duplicate NSPrivacyAccessedAPIType entry: {api_type}")
        reasons = entry.get("NSPrivacyAccessedAPITypeReasons")
        if not isinstance(reasons, list):
            raise ValueError(f"NSPrivacyAccessedAPITypeReasons for {api_type} must be a list of strings")
        if not all(isinstance(reason, str) and reason for reason in reasons):
            raise ValueError(
                f"NSPrivacyAccessedAPITypeReasons for {api_type} must contain only non-empty strings"
            )
        if len(reasons) != len(set(reasons)):
            raise ValueError(f"duplicate NSPrivacyAccessedAPITypeReasons entry for {api_type}")
        by_type[api_type] = set(reasons)

    unexpected_types = sorted(set(by_type) - set(EXPECTED_REASONS))
    if unexpected_types:
        raise ValueError(f"PrivacyInfo.xcprivacy contains unexpected API type(s): {', '.join(unexpected_types)}")
    missing_types = sorted(set(EXPECTED_REASONS) - set(by_type))
    if missing_types:
        raise ValueError(f"PrivacyInfo.xcprivacy missing API type(s): {', '.join(missing_types)}")
    for api_type, expected_reasons in EXPECTED_REASONS.items():
        actual_reasons = by_type[api_type]
        if actual_reasons != expected_reasons:
            missing = sorted(expected_reasons - actual_reasons)
            extra = sorted(actual_reasons - expected_reasons)
            parts = []
            if missing:
                parts.append(f"missing {', '.join(missing)}")
            if extra:
                parts.append(f"unexpected {', '.join(extra)}")
            raise ValueError(f"PrivacyInfo.xcprivacy {api_type} reason mismatch ({'; '.join(parts)})")


def validate_info_plist(path: Path) -> dict:
    data = _load_plist(path, "Info.plist")
    if data.get("CFBundleIdentifier") != "app.totaldrop.ios":
        raise ValueError("CFBundleIdentifier must be app.totaldrop.ios")
    if data.get("ITSAppUsesNonExemptEncryption") is not True:
        raise ValueError("ITSAppUsesNonExemptEncryption must be boolean true")
    if not str(data.get("CFBundleVersion", "")).isdigit():
        raise ValueError("CFBundleVersion must be strictly numeric")
    if not isinstance(data.get("UILaunchScreen"), dict):
        raise ValueError("Info.plist must declare UILaunchScreen dictionary (TN3192)")
    for orient_key in ("UISupportedInterfaceOrientations", "UISupportedInterfaceOrientations~ipad"):
        orients = data.get(orient_key)
        if (
            not isinstance(orients, list)
            or len(orients) != len(REQUIRED_ORIENTATIONS)
            or set(orients) != set(REQUIRED_ORIENTATIONS)
        ):
            raise ValueError(f"Info.plist {orient_key} must include all 4 iPad orientations")
    desc = data.get("NSLocalNetworkUsageDescription")
    if not isinstance(desc, str) or not desc.strip():
        raise ValueError("Info.plist must include NSLocalNetworkUsageDescription")
    return data


def validate_infoplist_xcstrings(xcstrings_path: Path, status_path: Path, expected_en: str) -> None:
    raw = _read_regular_bytes(xcstrings_path, "InfoPlist.xcstrings").decode("utf-8")
    data = json.loads(raw)
    if data.get("sourceLanguage") != "en":
        raise ValueError("InfoPlist.xcstrings sourceLanguage must be en")
    entry = (data.get("strings") or {}).get("NSLocalNetworkUsageDescription")
    if not isinstance(entry, dict):
        raise ValueError("InfoPlist.xcstrings missing NSLocalNetworkUsageDescription")
    locs = entry.get("localizations")
    if not isinstance(locs, dict):
        raise ValueError("InfoPlist.xcstrings NSLocalNetworkUsageDescription missing localizations")
    # l10n/status.json carries 36 keys when base aliases exist (e.g. zh vs zh-Hans/zh-Hant, pt vs pt-BR/pt-PT).
    # Require all 35 canonical Apple catalog locales matching InfoPlist.xcstrings.
    status_data = json.loads(_read_regular_bytes(status_path, "l10n/status.json").decode("utf-8"))
    langs = {k.replace("_", "-") for k in status_data["languages"].keys()}
    expected_locales = {k for k in langs if k not in ("pt", "zh")} | {"en"}
    actual_locales = set(locs.keys())
    missing = sorted(expected_locales - actual_locales)
    if missing:
        raise ValueError(f"InfoPlist.xcstrings missing locale(s): {', '.join(missing)}")
    if len(actual_locales) < 35:
        raise ValueError(f"InfoPlist.xcstrings must contain >= 35 locales, got {len(actual_locales)}")
    for loc, payload in locs.items():
        unit = (payload or {}).get("stringUnit") or {}
        val = unit.get("value")
        if not isinstance(val, str) or not val.strip():
            raise ValueError(f"InfoPlist.xcstrings empty value for locale {loc}")
    en_val = locs["en"]["stringUnit"]["value"]
    if en_val != expected_en:
        raise ValueError(f"InfoPlist.xcstrings en value mismatch: {en_val!r} != {expected_en!r}")


def validate_all(target_dir: Path, xcstrings_path: Path, status_path: Path) -> None:
    validate_privacy_manifest(target_dir / "PrivacyInfo.xcprivacy")
    info = validate_info_plist(target_dir / "Info.plist")
    validate_infoplist_xcstrings(xcstrings_path, status_path, info["NSLocalNetworkUsageDescription"])


def _expect_fail(fn, label: str) -> None:
    try:
        fn()
    except ValueError:
        return
    raise AssertionError(f"expected ValueError for {label}")


def run_self_test(target_dir: Path, xcstrings_path: Path, status_path: Path) -> None:
    validate_all(target_dir, xcstrings_path, status_path)
    with tempfile.TemporaryDirectory() as tmp:
        td = Path(tmp)
        valid_manifest = (target_dir / "PrivacyInfo.xcprivacy").read_bytes()

        bad_sdk = td / "bad-sdk.xcprivacy"
        bad_sdk.write_bytes(valid_manifest.replace(b"3B52.1", b"0A2A.1"))
        _expect_fail(lambda: validate_privacy_manifest(bad_sdk), "SDK-only 0A2A.1 reason")

        bad_link = td / "link.xcprivacy"
        os.symlink(target_dir / "PrivacyInfo.xcprivacy", bad_link)
        _expect_fail(lambda: validate_privacy_manifest(bad_link), "symlink manifest")

        info = _load_plist(target_dir / "Info.plist", "Info.plist")
        bad_info = td / "Info.plist"
        bad_info_dict = dict(info)
        bad_info_dict.pop("UILaunchScreen")
        bad_info.write_bytes(plistlib.dumps(bad_info_dict))
        _expect_fail(lambda: validate_info_plist(bad_info), "missing UILaunchScreen")

        xc = json.loads(xcstrings_path.read_text(encoding="utf-8"))
        xc["strings"]["NSLocalNetworkUsageDescription"]["localizations"].pop("tr")
        bad_xc = td / "InfoPlist.xcstrings"
        bad_xc.write_text(json.dumps(xc), encoding="utf-8")
        _expect_fail(
            lambda: validate_infoplist_xcstrings(bad_xc, status_path, info["NSLocalNetworkUsageDescription"]),
            "missing tr locale",
        )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target-dir", type=Path, default=ROOT / "target-ipados-arm64")
    parser.add_argument(
        "--xcstrings",
        type=Path,
        default=ROOT / "ui-swiftui-ipados" / "Resources" / "InfoPlist.xcstrings",
    )
    parser.add_argument("--status", type=Path, default=ROOT / "l10n" / "status.json")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        run_self_test(args.target_dir, args.xcstrings, args.status)
        print("iPadOS Apple plist & 35-locale InfoPlist.xcstrings audit + self-test OK (C617.1, 3B52.1, 35F9.1).")
        return 0
    validate_all(args.target_dir, args.xcstrings, args.status)
    print("iPadOS Apple plist & 35-locale InfoPlist.xcstrings audit OK (C617.1, 3B52.1, 35F9.1).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
