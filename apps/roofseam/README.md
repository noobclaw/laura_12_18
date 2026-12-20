# RoofSeam

The iPhone and Android apps share a calculation model and matching test fixtures. The working job, unit prices and revision history live on the device. Select a face on Pitch, edit its dimensions, then use Metal Seam for its cuts or Takeoff for the whole job. The free tier supports two faces and unlimited revision snapshots. Pro unlocks more faces, building numbers and client PDFs.

## File inventory

<details>
<summary>88 repository-relative paths</summary>

```text
.github/workflows/roofseam-ci.yml
.github/workflows/roofseam-testflight.yml
apps/roofseam/.gitignore
apps/roofseam/audit.ps1
apps/roofseam/README.md
apps/roofseam/android/gradle.properties
apps/roofseam/android/gradlew
apps/roofseam/android/gradlew.bat
apps/roofseam/android/settings.gradle.kts
apps/roofseam/android/app/build.gradle.kts
apps/roofseam/android/app/src/permissions.xml
apps/roofseam/android/app/src/main/AndroidManifest.xml
apps/roofseam/android/app/src/main/assets/Inter-LICENSE.txt
apps/roofseam/android/app/src/main/java/com/lauraco/roofseam/Blueprint.kt
apps/roofseam/android/app/src/main/java/com/lauraco/roofseam/Engine.kt
apps/roofseam/android/app/src/main/java/com/lauraco/roofseam/Export.kt
apps/roofseam/android/app/src/main/java/com/lauraco/roofseam/MainActivity.kt
apps/roofseam/android/app/src/main/java/com/lauraco/roofseam/Screens.kt
apps/roofseam/android/app/src/main/java/com/lauraco/roofseam/Store.kt
apps/roofseam/android/app/src/main/java/com/lauraco/roofseam/Strings.kt
apps/roofseam/android/app/src/main/res/drawable-nodpi/brand.png
apps/roofseam/android/app/src/main/res/font/inter500.ttf
apps/roofseam/android/app/src/main/res/font/inter700.ttf
apps/roofseam/android/app/src/main/res/mipmap-hdpi/ic_launcher.png
apps/roofseam/android/app/src/main/res/mipmap-hdpi/ic_launcher_round.png
apps/roofseam/android/app/src/main/res/mipmap-mdpi/ic_launcher.png
apps/roofseam/android/app/src/main/res/mipmap-mdpi/ic_launcher_round.png
apps/roofseam/android/app/src/main/res/mipmap-xhdpi/ic_launcher.png
apps/roofseam/android/app/src/main/res/mipmap-xhdpi/ic_launcher_round.png
apps/roofseam/android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png
apps/roofseam/android/app/src/main/res/mipmap-xxhdpi/ic_launcher_round.png
apps/roofseam/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png
apps/roofseam/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_round.png
apps/roofseam/android/app/src/main/res/values/strings.xml
apps/roofseam/android/app/src/main/res/values-de/strings.xml
apps/roofseam/android/app/src/main/res/values-es/strings.xml
apps/roofseam/android/app/src/main/res/values-fr/strings.xml
apps/roofseam/android/app/src/main/res/values-it/strings.xml
apps/roofseam/android/app/src/main/res/values-ja/strings.xml
apps/roofseam/android/app/src/main/res/values-ko/strings.xml
apps/roofseam/android/app/src/main/res/values-pt/strings.xml
apps/roofseam/android/app/src/main/res/values-zh-rCN/strings.xml
apps/roofseam/android/app/src/main/res/values-zh-rTW/strings.xml
apps/roofseam/android/app/src/main/res/xml/extraction.xml
apps/roofseam/android/app/src/main/res/xml/sheets.xml
apps/roofseam/android/app/src/test/java/com/lauraco/roofseam/EngineTest.kt
apps/roofseam/android/app/src/test/java/com/lauraco/roofseam/ExportTest.kt
apps/roofseam/android/gradle/wrapper/gradle-wrapper.jar
apps/roofseam/android/gradle/wrapper/gradle-wrapper.properties
apps/roofseam/ios/project.yml
apps/roofseam/ios/RoofSeam/Blueprint.swift
apps/roofseam/ios/RoofSeam/Engine.swift
apps/roofseam/ios/RoofSeam/Export.swift
apps/roofseam/ios/RoofSeam/Info.plist
apps/roofseam/ios/RoofSeam/Inter-LICENSE.txt
apps/roofseam/ios/RoofSeam/inter500.ttf
apps/roofseam/ios/RoofSeam/inter700.ttf
apps/roofseam/ios/RoofSeam/PrivacyInfo.xcprivacy
apps/roofseam/ios/RoofSeam/RoofSeamApp.swift
apps/roofseam/ios/RoofSeam/Screens.swift
apps/roofseam/ios/RoofSeam/Store.swift
apps/roofseam/ios/RoofSeam/Assets.xcassets/Contents.json
apps/roofseam/ios/RoofSeam/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
apps/roofseam/ios/RoofSeam/Assets.xcassets/AppIcon.appiconset/Contents.json
apps/roofseam/ios/RoofSeam/Assets.xcassets/roofseam_brand.imageset/brand.png
apps/roofseam/ios/RoofSeam/Assets.xcassets/roofseam_brand.imageset/Contents.json
apps/roofseam/ios/RoofSeam/de.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/de.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/en.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/en.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/es.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/es.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/fr.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/fr.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/it.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/it.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/ja.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/ja.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/ko.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/ko.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/pt.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/pt.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/zh-Hans.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/zh-Hans.lproj/Localizable.strings
apps/roofseam/ios/RoofSeam/zh-Hant.lproj/InfoPlist.strings
apps/roofseam/ios/RoofSeam/zh-Hant.lproj/Localizable.strings
apps/roofseam/ios/RoofSeamTests/RoofSeamTests.swift
apps/roofseam/privacy/index.html
```

</details>

## Measurements and estimating assumptions

- Each plane is a single measured face. Enter both slopes of a gable separately. Enter the full run to the eave, including any overhang. The diagram's small extension illustrates the overhang. The horizontal run stays fixed during pitch changes. Editing the rafter length back-calculates that run.
- For live tilt, rest the phone parallel to the roof surface and hold still. Tap again to keep the reading. The instrument clamps to 1–24 inches per foot. Check against a known reference before field use.
- Gable, shed and dormer faces use rectangles. Hip cuts use two equal horizontal insets capped at half the eave width. The initial 45° developed cut follows Set B. Choose equal pitches to derive the inset from the horizontal run, or enter the measured inset. A valley uses mirrored triangles meeting at the midpoint of the eave.
- Center the panel layout and split the residual width between the outer blanks. Cut the longest edge of each blank plus the selected hem. The CSV gives face heights at both edges before hemming, net width and total blank length. For an apex inside a panel, follow the elevation as well as both edge heights. Coil is the sum of blank lengths, including hems, before waste.
- Clip counts include both ends of each nonzero interior seam with intermediate clips at the chosen maximum spacing. Allow two pancake screws per clip. Trim follows each face perimeter. Ridge cap includes the diagonal hips. Shared edges between separately entered faces need reconciliation. Verify site dimensions, attachment schedules, trim overlaps and manufacturer requirements before ordering or cutting.
- The default waste is 15% for jobs containing hips or valleys and 10% otherwise. A custom percentage applies to the whole job until automatic waste is restored. Quantities use three bundles per square, ten squares per underlayment roll, two per ice and water roll, and 320 nails per waste-adjusted square. Both membranes assume full coverage. Bundles and rolls round up after combining faces.
- Prices are editable sample USD rates. Labor and tear-off use net area. A roofing square is 100 ft². Set any excluded service to zero. Monetary amounts round to cents per line. Each saved revision retains its own rates and quantities. The on-screen comparison uses the selected snapshot and current draft.
- Save a revision before exporting its Pro PDF. The PDF is a flattened record of the saved figures. From Rev 2 onward an additional page compares the preceding snapshot. Flattening provides no encryption, digital signature or tamper detection. The free 1080 × 1350 PNG summarizes the current draft.

## Verification and distribution

Run `apps/roofseam/audit.ps1` in PowerShell for static checks. The two workflows target `noobclaw/laura_12_18` on `app/roofseam`. CI runs Android unit tests including the native Robolectric PDF test, lint, APK and bundle builds, permission checks, XcodeGen, simulator XCTest and asset inspection. The TestFlight workflow signs and verifies the IPA before uploading on pushes. Manual dispatch supports disabling upload.

Store setup requires the nonconsumable `com.lauraco.roofseam.pro_unlock` at US$19.99 in both stores. The billing screens use the store price when available. Signing and distribution require the Android keystore and Apple account secrets referenced in the workflows. Serve `privacy/index.html` at `https://256btc.com/privacy/roofseam/` to enable the language-specific policy links.
