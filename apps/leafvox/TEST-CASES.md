# LeafVox 1.0 verification

The native suites live in `ios/LeafVoxTests/LeafVoxTests.swift` and `android/app/src/test/java/com/lauraco/leafvox/LeafVoxTest.kt`. The table separates their assertions from release checks that require physical devices, sandbox purchases or visual inspection. A passing static audit does not certify either native build.

| Case | Automated coverage | Release check |
| --- | --- | --- |
| TC-01 · C-02 | Sample content, layout and free shelf | Clear app data. Confirm two immediately accessible documents, no sign-in and no purchase screen. Play both. |
| TC-02 · C-03 | Shared four-page fixture and shuffled synthetic lines | Import a real two-column PDF with aligned baselines. Verify all left lines precede the right column on each page. Compare with the original. |
| TC-03 · C-03 | 40% threshold, both margins, page numbers, original fragments and manual override | Toggle each filter and individual blocks during play. Check the original words return and Reset clears overrides. |
| TC-04 · C-03 | Inline numeric and author citations, rejoined word and retained source | Check hyphenation across a scan, a text PDF and an EPUB. Check the last word of each column. |
| TC-05 · C-03 | Per-document language and offline voice selection | Choose German, read numbers and abbreviations, open an English document, then return. Confirm the German selection persists. |
| TC-06 · C-04 | Local-only Android voice selection, iOS simulator fallback, permission allowlist | Install a local voice, listen in airplane mode, lock screen, skip, interrupt with a call and check sleep timers. On physical iPhone, download and cancel Studio, retry, relaunch offline, listen and delete the pack. Check no network requests during playback. |
| TC-07 · C-03 | JSON reopen, cursor, bookmarks, elapsed time and language | Force-quit mid-sentence, reopen and resume. Check the highlighted word and that the next sentence plays only once. |
| TC-08 · C-01/C-05 | Product ID, three personal documents, preview at 299 and 300 seconds | Test sandbox purchases, refunds and restore on both stores. Verify the price against the storefront. Confirm system speech continues after preview and the counter is independent for each document. |
| TC-09 | PNG bytes, 1080 × 1350 pixels and hidden title independence | Share both modes to Files. Confirm private mode omits the quote and name, including the filename. |
| TC-10 | All locale keys, iOS bundle selection and compiled resources | Switch all ten languages while staying in Settings. Inspect long labels, the camera prompt, dark mode and the four screens against the approved reference. |

## CI and distribution

The app directory belongs at `apps/leafvox` on `noobclaw/laura_app_1`, branch `app/leafvox`. The requested copies of both workflow definitions are in `workflows/`. GitHub discovers those definitions at the repository root under `.github/workflows/`. Keep the app copies for the audit. The CI job builds both targets. TestFlight is a separate manual dispatch and its upload input defaults to true.

The Android job expects ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD. The TestFlight job expects ASC_API_KEY_P8, ASC_API_KEY_ID, ASC_ISSUER_ID, APPLE_TEAM_ID, IOS_DEV_CERT_P12 and IOS_CERT_PASSWORD. Store configuration needs the one-time product `com.lauraco.leafvox.pro` on both platforms. Confirm the feedback mailbox `support@256btc.com` before shipping.

## Reading sample and scope

The two-page academic sample is a reflowed teaching excerpt. It combines the mockup's reading example, one attributed quotation from [Vaswani et al., section 3.2.2](https://arxiv.org/pdf/1706.03762) and a reading note. The shared JSON supplies geometry directly. The app does not bundle the complete paper or Kokoro weights.

The speed display and waveform seek position use estimated reading duration. The waveform is illustrative. System word timing comes from speech callbacks when the installed engine provides them. Studio uses elapsed WAV time for an approximate cursor. The shipped Android ML Kit recognizer is for Latin-script OCR. EPUB and DOCX support covers unencrypted text and does not preserve rich formatting.
