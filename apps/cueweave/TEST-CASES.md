# CueWeave release checks

The PowerShell audit reads source files. The native suites are configured for the CueWeave Actions workflow. The device column records additional release checks that require native hardware, an account or store sandbox.

| Case | Automated coverage | Device or store check |
| --- | --- | --- |
| TC-01 | The iOS host opens a fresh project list, finds the demo media and routes into the editor. Android decodes the same timed transcript and checks the selected word at 12.480 seconds. | Open the demo on a fresh install. Confirm there is no account prompt. Compare all four main screens to the approved sheet. |
| TC-02 | Both suites replace one word and subdivide its interval. They compare the unaffected words and reject insufficient duration. | Edit a highlighted word while paused. Reopen the project and check neighboring times. |
| TC-03 | Split, merge, wrap, clamp shifts and compare anchors on both platforms. | Split in the middle of a line. Merge with the following cue and scrub across the join. |
| TC-04 | Parse CRLF, UTF-8, accents, CJK and multiline text from the same fixture. Compare canonical SRT and VTT and reject invalid intervals. | Choose subtitles on the home screen, attach a movie and replace the subtitles inside the editor. |
| TC-05 | XCTest creates a 720 × 1280 movie with 60 frames, burns captions, checks duration, size, rate, a gold highlight in decoded pixels and rejection of missing audio. Android tests metadata failures and expected orientation. | Exercise MediaCodec on physical devices with portrait rotation metadata, landscape, square, audio and silence, at 24, 25, 30 and 60 FPS. Compare playback, audio sync and visible caption positions. |
| TC-06 | Both suites test the free boundary, second export and Pro access. XCTest checks the review cooldown. | Exercise localized price, cancellation, pending purchase, restore and revocation. Dismiss the share sheet and share the saved MP4 again. |
| TC-07 | Check the offline Speech flag, silent-video fallback, model identities and packaged Android model inputs. | Try airplane mode with installed Apple speech resources, both downloaded Whisper variants and Android English speech. Interrupt model installation, retry and delete it. |
| TC-08 | Verify PNG format and 1080 × 1350 pixels with ImageRenderer and Android native graphics under Robolectric. | Share from home and editor using an actual receiving app. |
| TC-09 | Audit every localized table. XCTest switches languages and compares compiled keys. Robolectric checks the translated Projects heading in all ten configurations. | Switch languages without restarting. Inspect controls, font fallback and clipping at multiple text sizes. |

## Deployment

Keep the app under `apps/cueweave`. GitHub discovers the two templates when installed as `.github/workflows/cueweave-ci.yml` and `.github/workflows/cueweave-testflight.yml` in `noobclaw/laura_app_1`. Both require `app/cueweave`. Manual dispatch requires a workflow registered on the default branch. The TestFlight upload option is enabled by default on manual dispatch.

The workflows prepare demo media from the supplied triptych before generating the Xcode project or starting Gradle. The Android job also verifies the [English model archive digest](https://huggingface.co/rhasspy/vosk-models/blob/main/en/vosk-model-small-en-us-0.15.zip) and checks that the model is inside the APK. The Android app has no runtime download step. The optional iOS Whisper models are fetched on demand.

Android signing uses `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`. Apple signing and upload use `APPLE_TEAM_ID`, `IOS_DEV_CERT_P12`, `IOS_CERT_PASSWORD`, `ASC_API_KEY_ID`, `ASC_API_ISSUER_ID` and `ASC_API_KEY_P8`. Configure the non-consumable product in both stores using the identifier from `shared/store_listing.json`.
