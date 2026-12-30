- **iPadOS:** Add baseline `target-ipados-arm64/Info.plist` (`UILaunchScreen`,
  all four iPad orientations, `ITSAppUsesNonExemptEncryption = true`),
  `PrivacyInfo.xcprivacy` (`C617.1`, `3B52.1`, `35F9.1`), 35-locale
  `ui-swiftui-ipados/Resources/InfoPlist.xcstrings`, and CI-enforced
  `tools/verify-apple-plists.py` validation (#20).
