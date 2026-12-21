# LoopDeck

LoopDeck is an offline practice deck for iPhone and Android. Start with Midnight Riff, Pocket Groove or Melodic Etude. The apps synthesize the WAVs locally when selected. The video stage appears for movies. Tap the track header to collapse it or the library icon to switch songs.

**Local Audio Files, Voice Memos & Camera Roll Videos — No Streaming DRM**

## Build and release

- Run `./apps/loopdeck/Audit.ps1` in PowerShell from the repository root to check source configuration, localization parity and required assets.
- For iOS 16 and later, run `xcodegen generate` in `apps/loopdeck/ios`. Open LoopDeck.xcodeproj and test the LoopDeck scheme on an iPhone simulator.
- For Android, install JDK 17 and SDK 36. From `apps/loopdeck/android` run `bash gradlew :app:assembleDebug :app:bundleRelease :app:testDebugUnitTest :app:lintDebug`. On Windows use `gradlew.bat`.
- CI targets `noobclaw/laura_12_18` on `app/loopdeck`. Release signing needs ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD. CI retains the signed bundle as an artifact for the organization account.
- TestFlight runs only by manual dispatch. Supply APPLE_TEAM_ID, ASC_API_KEY_ID, ASC_API_ISSUER_ID, ASC_API_KEY_P8, IOS_DEV_CERT_P12 and IOS_CERT_PASSWORD as Actions secrets. Turn off the upload input for a signed archive and package verification without submission. The store entry must use `com.lauraco.loopdeck`.
- Both stores use the non-consumable `com.lauraco.loopdeck.pro_unlock`. Provision it in each store for live pricing, purchase and restore testing. [Privacy policy](https://256btc.com/privacy/)

## Practice and interchange

The free plan has three swappable imported tracks plus the demos, full-length playback, three saved sections per track, all transport and video controls, and PNG sharing. Pro enables unlimited saves, the trainer, EQ, marker exchange and WAV export. With Loop on, WAV export uses the A–B range. Turn Loop off for the full track.

A UTF-8 `.loopdeck` file contains the track name and sections. Import merges distinct validated sections into the current track. Each file is limited to 4 MiB. The EQ field stores bass, mid and treble in integer decibels. Fine cents default to zero. Example for Midnight Riff:

```json
{
  "trackName": "Midnight Riff",
  "sections": [
    {"title":"Bridge","startSec":4.2,"endSec":8.5,"tempoPct":75,"pitchSemitones":-2,"cents":25,"eqPreset":"0,3,-2"}
  ]
}
```

The iOS engine queues audio segments in sample frames. Movie soundtracks are extracted for the same pitch and EQ path, with the AVPlayer picture following the audio clock. Android decodes a temporary mono PCM cache for waveform analysis, audio looping and export. The cache requires free space proportional to recording length. AudioTrack streams contiguous loop frames. MediaPlayer handles full playback, video and fallback playback. Video seeks and fallback seeks can have device-dependent latency. The BILLING-only permission set excludes a foreground playback service, so Android background playback depends on process lifetime.

## Device checks before release

| Case | Check |
| --- | --- |
| TC-LD-01 | In airplane mode, audition each demo and import local MP3, M4A, WAV, FLAC, MP4 and MOV samples. Try the system video picker, cancel it and retry. Confirm unsupported or protected codecs fail without consuming a slot. |
| TC-LD-02 | Check wrap continuity and pitch at 25%, 75% and 200%. Move the playhead while playing. Switch apps, lock the phone and use headset controls. Verify video sync after seeks. |
| TC-LD-03 | Play past one minute. Fill all three imported slots, remove one and replace it. Test store sandbox purchase, cancellation, pending purchase and restore. |
| TC-LD-04 | Check mirror and pinch in portrait and landscape. Trim each handle, save, apply, delete and undo. Start at 65% and confirm the trainer reaches 100% on wrap 14 with five-point increments every two wraps. |
| TC-LD-05 | Exchange marker packs between platforms. Import twice, then try an invalid range. Listen to the exported WAV, check duration and confirm the share card measures 1080 × 1350. Switch all ten languages offline. |
