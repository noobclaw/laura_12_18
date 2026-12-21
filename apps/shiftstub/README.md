# ShiftStub

ShiftStub stores the timecard locally. The iPhone project requires XcodeGen and iOS 16 or newer. Android requires JDK 17, Android SDK 36 and the included Gradle wrapper.

## Running and checking

- In `ios`, run `xcodegen generate`, open `ShiftStub.xcodeproj`, choose the ShiftStub scheme and run on an iPhone. Use Product → Test for XCTest.
- In `android`, run `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug :app:bundleRelease`. The JVM test serializes the shared report layout with a test-only Kotlin PDF writer. Android exports use `PdfDocument`.
- Run `powershell -NoProfile -ExecutionPolicy Bypass -File apps/shiftstub/Audit.ps1` from the repository root for source and asset checks.
- CI runs on `noobclaw/laura_12_18` branch `app/shiftstub`. Set the Android upload secrets named in the signing step. The release AAB stays in Actions artifacts.
- Configure the one-time product `com.lauraco.shiftstub.pro_unlock` for both stores. TestFlight runs only by manual dispatch on the same branch. It uses the ASC API key, Apple team and P12 secrets in the workflow. Disable the upload input to verify an archive without submitting it.

## Payroll conventions

- The example week ends on the installation date. Its four warehouse shifts and one freelance shift show 40 paid hours on a normal week. The warehouse uses a 31-hour weekly threshold, a flat overtime rate of 30, night differential of 2.50, and 6 in tips on the final night. The freelance shift has 18 in tips. Clearing the demo preserves shifts entered by the user and jobs needed by those shifts or a live punch. Reset is available while the ledger contains only sample data or is empty.
- The time zone at creation stays with the ledger through backup and restore. Shifts use elapsed seconds, with overnight end times on the following calendar day. The unpaid break is centered. A punch shorter than its default break receives no automatic deduction.
- Daily and weekly overtime accumulate per job by shift start date. Weekends and night differential follow the actual local time of paid intervals, including overtime. Biweekly periods alternate from the week containing January 5, 1970. Pay periods include their first day and end just before the next period starts.
- Net is an estimate. Tax defaults to 18% and additional deductions to zero. Both are percentages of gross including tips. Rounding occurs per shift, to whole yen or two decimals. Currency selection changes the unit without FX conversion. Editing a job recalculates its history.
- Scheduled shifts stay separate until edited into worked shifts. Enable the forecast to include them in the selected period and see the next 28 days. The card and PDF use the selected period. The privacy switch applies only to the image. All-job CSV includes scheduled rows and a total across the file.

## Data portability

The UTF-8 JSON archive contains version 1, a Base64-encoded UTF-8 ledger and its lowercase SHA-256 digest. Integrity checking detects accidental corruption. It does not encrypt the file or authenticate its author. Keep copies private. Purchases are excluded. Restore validates the data before replacing the local ledger and is unavailable during a live punch.

For legacy CSV, map job, date, start and end. Rate, unpaid break in minutes or HH:mm, and tips are optional. Use ISO dates or slash dates with the day-first option as appropriate. New jobs without a mapped rate start at zero. Match existing jobs by name. Identical job and start/end timestamps are skipped. Use the backup format for exact transfer of job rules, pay settings and active punches.
