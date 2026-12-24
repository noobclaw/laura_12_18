# RentLedger

The iPhone and Android apps use the identifier `com.lauraco.rentledger`. Both use the one-time store product `com.lauraco.rentledger.pro_unlock`. Store pricing comes from the connected store account.

## Run and verify

- On macOS with Xcode and XcodeGen, run `cd apps/rentledger/ios && xcodegen generate`. Open `RentLedger.xcodeproj`, select an iPhone simulator and run the RentLedger scheme. Use Product → Test for XCTest.
- With JDK 17 and Android SDK 36, run `cd apps/rentledger/android` and `bash gradlew :app:assembleDebug :app:bundleRelease :app:testDebugUnitTest :app:lintDebug`. On Windows use `gradlew.bat`. JUnit tests the shared report layout with a JVM PDF writer. Android exports use the native `PdfDocument`.
- Run `pwsh -File apps/rentledger/self-check.ps1` for source, asset, translation and workflow checks. The packaged permission and device-family checks require built artifacts.
- CI targets `noobclaw/laura_12_18` on `app/rentledger`. AAB signing uses the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. The workflow produces an artifact and does not publish to Play.
- The separate manual TestFlight workflow uses `ASC_API_KEY_P8`, `ASC_API_KEY_ID`, `ASC_API_ISSUER_ID`, `APPLE_TEAM_ID`, `IOS_DEV_CERT_P12` and `IOS_CERT_PASSWORD`. Leave upload unchecked for an archive and package validation run without submitting to TestFlight.

## Accounting conventions

The initial demo is relative to the device date. Clear demo units before entering live records. Clearing a demo unit removes its associated records, including edits. Reset is available on an empty or demo-only ledger.

The rent roll includes transactions through the selected month. The itemized ledger and tenant statements show the full history. Adding a unit posts the first rent charge. Post rent adds the next scheduled charge from the original start date. A selected charge has priority, then the oldest open items receive the remainder. Unused payments become credit and are allocated automatically as new charges are posted.

Cash flow uses actual receipts less all recorded expenses. NOI adds mortgage interest back. Imported opening credits affect balances without counting as new receipts. The annual tax summary groups by property, counts deductible expenses, lists excluded amounts separately and groups HOA dues under Other. The co-owner gets the remainder after rounding the first ownership share to cents. The PDF is an accountant summary, not a filed IRS return.

The currency setting changes how amounts are labeled. It does not convert exchange rates. Review OCR amounts before saving. Inspection and lease alerts appear in Properties within 30 days of the date or when overdue.

## Data portability

Use Settings to import a UTF-8 comma- or semicolon-delimited rental list from Landlordy, Landlord Studio or a spreadsheet. Map one row per unit. A nonzero opening balance requires an as-of date. Use positive amounts for money owed and negative amounts for credit.

```csv
property,unit,tenant,rent,openingBalance,date
"Oak, West",204,A. Chen,2400,85.00,2026-12-01
```

Full CSV export is a detailed transaction report. Use a portable backup for round trips including receipt images. The version 1 archive holds a Base64 JSON payload and its SHA-256 checksum. A checksum detects corruption and does not encrypt data or authenticate the sender. Treat backups as sensitive. Restore replaces the current ledger after preview. App locks and store entitlements stay outside the archive.

`example.rlbackup` is a synthetic one-unit fixture for both test suites. The restored balance is AUD 85.00.
