# Task B: Xcode checklist for the DAT 1.1.0 upgrade

Nothing here was compiled (Linux box). Every symbol was cross-checked against
`/workspace/meta-glasses-research/meta-wearables-dat-ios` (CHANGELOG, AGENTS.md, plugin skills,
CameraAccess sample) and the Meta docs text. The SDK ships as a binary, so there was no
`.swiftinterface` to check against. Items marked UNVERIFIED are the ones to look at first.

Paths are under `ClaudeVision/ios/`.

## 0. Setup

- [ ] Xcode 26.4 or later (docs: getting-started). `xcodeVersion` in `project.yml` still says "26.0", harmless.
- [ ] If you regenerate with `xcodegen`, check the generated project matches the hand-edited `project.pbxproj` (package, deployment target, entitlements).
- [ ] File > Packages > Reset Package Caches, then resolve. Should pick `meta-wearables-dat-ios` 1.1.0 or later (`upToNextMajor`, so < 2.0.0).
- [ ] Repo URL changed from `facebook/meta-wearables-dat-ios` to `meta/meta-wearables-dat-ios` (the URL the 1.1.0 README and docs use). GitHub should redirect the old one, but confirm it resolves.
- [ ] Deployment target is now 17.2 (SDK minimum since 0.9.0). Was 17.0.

## 1. API changes in `ClaudeVision/Services/RayBanManager.swift`

| Old (0.x) | New (1.1.0) | Where |
|---|---|---|
| `StreamSession(streamSessionConfig:deviceSelector:)` | `Wearables.shared.createSession(deviceSelector:)` then `session.start()`, then `session.addCamera(config:)` and `camera.stream` | `RayBanManager.swift:184` (`startDeviceSession`), `:297` (`beginCamera`) |
| `StreamSessionConfig` | `StreamConfiguration` (same labels `videoCodec:resolution:frameRate:`) | `:301` |
| `StreamSessionState` | `StreamState` (same six cases) | `:326` |
| `StreamSessionError` | `StreamError` | `:391` |
| `await session.start()` / `await session.stop()` | sync `stream.start()`, `camera.stop()`, `deviceSession.stop()` | `:315`, `:206` |
| `.thermalCritical` | `.thermalHot` (plus new `.batteryLow`, `.peakPowerLimit`, `.audioStreamingError`, `.photoCaptureFailed`) | `:391` |
| `.deviceNotFound`, `.internalError` cases | removed from the explicit switch, handled by `default: error.localizedDescription` because I could not confirm they still exist | `:391` |
| (new) session state and error | `DeviceSession.statePublisher` and `errorPublisher`, `DeviceSessionState`, `DeviceSessionError` | `:253` |

Wearables.deviceStateStream(for:) was removed in 1.0.0. The app never used it, so nothing to change.

## 2. Spots I am not sure about (check these on a Mac)

1. **Compile check on every `switch`.** I only named enum cases that appear in the changelog, AGENTS.md, skills or docs.
   - `StreamError`: `.deviceNotConnected .permissionDenied .hingesClosed .thermalHot .batteryLow .peakPowerLimit .timeout .videoStreamingError .audioStreamingError .photoCaptureFailed` (`:391-402`). `.timeout` and `.videoStreamingError` are only mentioned in old changelog entries and the 1.1.0 "Changed" list, so they are the likeliest to be wrong.
   - `DeviceSessionError`: `.noEligibleDevice .notRegistered .insufficientSDKVersion .datAppOnTheGlassesUpdateRequired .dwaOutOfStuRange` (`:285-293`, `:407-414`).
   - If one does not exist, delete that line and let `default` handle it.
2. **`if case .dwaOutOfStuRange = error`** (`:287`) assumes it is a plain case with no payload. If it has associated values this pattern still compiles, but check.
3. **Permission is requested BEFORE the session is created** (`:150`, `ensureCameraPermission`). The Meta sample does it the other way round (session started, then permission, then `addCamera`). I did it first so the session is not alive while the app jumps to Meta AI and back. Docs do not require either order. If `checkPermissionStatus(.camera)` throws `PermissionError.noDevice` when no session is up, move the permission step into `beginCamera` like the sample does.
4. **`listen` closures with explicit param types** (`:253-258`, `:326`, `:356`, `:379`). Same style as the old code. Concurrency warnings or errors are possible under Swift 6 settings; the target is still `SWIFT_VERSION 5.9`. `VideoFrame` is captured into a `@MainActor` Task and `makeUIImage()` runs on main, as before. Meta's docs suggest decoding off the main thread, so this is a possible later perf tweak.
5. **Stream `.stopped` handling** (`:334-348`). Mirrors the Meta sample (terminal: `camera?.stop()`, drop camera). I assumed `listen` does not replay an initial `.stopped` on subscribe, because the sample would break if it did. If the stream tears itself down instantly on start, that is the cause.
6. **`StreamConfiguration(videoCodec: .raw, resolution: .high, frameRate: 30)`** (`:301`). Valid per docs (frame rates 2, 7, 15, 24, 30; `.high` is 720x1280). `.raw` frames stop when the app is backgrounded (docs: camera-stream-processing). The app has the `audio` background mode so voice keeps working, but video frames will pause in the background. Switching to `.hvc1` would need a decoder (see the sample's `VideoFrameDecoder.swift`).
7. **Type names**: `MWDATCamera.Camera` and `MWDATCamera.Stream` are qualified like the sample. `Stream` would clash with `Foundation.Stream` otherwise.
8. **`session.state`** used in a log line (`:192`). The sample reads `session.state`, so it should exist.
9. **Background / app switch.** The Meta sample ends the session when the app enters the background. I did not copy that. Check that streaming recovers after: app goes to Meta AI for registration or permission, comes back; phone locks; app backgrounded for a while. Watch for `DeviceSessionError` or a stuck "Connecting".
10. **Unregistration** now stops every active `DeviceSession` (1.1.0). Handled via `.stopped` -> `resetState(preserveError: true)` (`:272-275`). Test: unregister from Meta AI while streaming.
11. **Registration errors.** `RegistrationError.unauthorized` is new in 1.1.0 and `register()` only prints and shows `localizedDescription` (`:90-100`), no exhaustive switch, so it compiles regardless. Check the message reads well.
12. **Other 1.x features not used**: `handleUrl(_:onRegistrationRequest:)` (registration started from Meta AI), `cancelRegistration(returnToMetaAI:)`, `DeviceSession.pause()/resume()`. `ClaudeVisionApp.swift` still uses `Wearables.shared.handleUrl(url)`, same as the 1.1.0 sample (`Views/RegistrationView.swift:39` in CameraAccess), so no code change there.

## 3. `ClaudeVisionApp.swift`

- [ ] No code change needed. `Wearables.configure()` and `handleUrl(_:)` are unchanged in the 1.1.0 sample. Confirm it builds.

## 4. Info.plist (`ClaudeVision/Info.plist`)

Compared with `samples/CameraAccess/CameraAccess/Info.plist` and AGENTS.md.

- [ ] `NSBonjourServices`: added `_bonjour._tcp` (kept `_http._tcp` for the gateway). Required for the Wi-Fi stream.
- [ ] `NSLocalNetworkUsageDescription`: reworded to mention glasses over Wi-Fi.
- [ ] `UIBackgroundModes`: now `audio`, `processing`, `bluetooth-central`, `bluetooth-peripheral`. Added `processing` and `bluetooth-central` (both in the sample and AGENTS.md checklist). Removed `external-accessory`.
- [ ] Removed `UISupportedExternalAccessoryProtocols` (`com.meta.ar.wearable`). Not in any 1.1.0 sample or doc. If the glasses fail to connect, this is the first thing to put back, along with `external-accessory`.
- [ ] `LSApplicationQueriesSchemes` (`fb-viewapp`) kept. Not in the sample, probably harmless. Remove if you want it to match exactly.
- [ ] `MWDAT` keys unchanged: `AppLinkURLScheme` (`claudevision://`, matches `CFBundleURLSchemes`), `MetaAppID`, `ClientToken`, `TeamID`, `Analytics > OptOut`. The `CrashReporting` key was removed in 1.1.0 and was not present here.
- [ ] **Developer Mode vs `MetaAppID`**: AGENTS.md / permissions skill say Developer Mode skips attestation when `MetaAppID` is empty, `0` or an unexpanded placeholder. `MetaAppID`/`ClientToken` now come from the `META_APP_ID`/`CLIENT_TOKEN` build settings (blank by default). Test registration with Developer Mode on and confirm it works with them blank.
- [ ] Consider moving `ClientToken` out of the committed plist (it is a secret-ish value). Not changed here.
- [ ] `NSBluetoothAlwaysUsageDescription` and `NSBluetoothPeripheralUsageDescription` still present (sample has both).

## 5. Entitlements (new file)

- [ ] `ClaudeVision/ClaudeVision.entitlements` added with `com.apple.developer.networking.HotspotConfiguration` and `com.apple.developer.networking.wifi-info` (same as the CameraAccess sample, minus its keychain group). Wired in `project.pbxproj` (`CODE_SIGN_ENTITLEMENTS`, both configs, plus file reference and group entry `B1A7C0DE5E1F4A2B9C3D4E01`) and in `project.yml`.
- [ ] In Signing & Capabilities, confirm "Hotspot Configuration" and "Access WiFi Information" show up. Both need a paid team and a provisioning profile that includes them, so you may need to let Xcode regenerate the profile.
- [ ] The `project.pbxproj` file reference ID is hand-made. Open the project and confirm there is no "missing file" warning and no duplicate.
- [ ] xcodegen quirk: if `xcodegen` also treats the `.entitlements` file as a source and complains, add an `excludes` entry or use xcodegen's `entitlements:` key instead.

## 6. On-device test plan

1. Fresh install, Developer Mode on, glasses on and connected. Settings > Connect Glasses via Meta AI. Check the app shows as unverified on the confirmation screen, accept.
2. First stream: Local Network prompt, possible Wi-Fi join prompt, Meta AI camera permission prompt.
3. Frames arrive, `frameCount` goes up, JPEGs reach the gateway.
4. Close hinges (expect `hingesClosed` message), reopen, start again.
5. Deny local network access (expect "Glasses disconnected..." message).
6. Unregister from Meta AI during a stream.
7. Glasses on old firmware or old Meta AI app (versions in README) to see the update messages.

---

# Display card (Task C): in-lens reply card on Ray-Ban Display

Nothing here was compiled (Linux box). Symbols were cross-checked against the 1.1.0 sources on disk:
`samples/DisplayAccess` (`DisplayViewModel.swift`, `CarMaintenanceDisplay.swift`),
`samples/BirdSpotter/.../DatGlassesSessionRepository.swift` (it attaches Display and Inputs to one shared session, the closest match to this app), the display-access skill, CHANGELOG, and `doc_display-ios.txt`, `doc_inputs.txt`, `doc_permissions-requests.txt`.

Paths are under `ClaudeVision/ios/`.

## What was added

- `ClaudeVision/Services/DisplayCardManager.swift` (new): `bind(session:deviceIdentifier:)`, `unbind()`, `showReply(_:)`, `clear()`, `configure(enabled:neuralBandDismiss:)`.
- `RayBanManager.swift:29` owns it. On session `.started` it calls `bind` with the same `DeviceSession` the camera uses (`:279`). `unbind()` runs in `stop()` (`:214`) and `resetState` (`:224`). No second session is created (docs: one session per device, one Display per session).
- `SessionViewModel.swift`: `showReply` called from `bridge.onReply` (`:112`) and the REST fallback (`:392`). Settings pushed via `applyDisplaySettings()` (`:94`, from `init` and `config.didSet`).
- `ClaudeConfig.swift`: `showRepliesInLens` (default true), `neuralBandDismiss` (default false), plus a custom `init(from:)` (`:62`) so old saved configs still load.
- `SettingsView.swift`: new "Lens Reply Card" section with both toggles.
- `project.yml` and `project.pbxproj`: products `MWDATDisplay` and `MWDATInputs` added. New pbxproj IDs all start with `D15C0A4D` (6 IDs, 12 lines).

## Facts from the docs that shaped it

- Device detection: `Wearables.shared.deviceForIdentifier(id)?.supportsDisplay()` (same as BirdSpotter). Ray-Ban Meta and Oakley return false, so we never call `addDisplay()` there.
- Permission: none. Docs list no `Permission` value for display (only camera, microphone), and Inputs "does not require a user-facing permission request". The glasses can still decline a gated capability at runtime (version-dependencies doc: `CAPABILITY_DENIED`), so `addDisplay()` is in a `do/catch` that just logs.
- Display flow: `session.addDisplay()` (session must be `.started`), then `display.start()`, wait for `.started`, then `try await display.send(view)`. Each send replaces the whole screen.
- The display sleeps after 25s without ending the session. We clear the card after 20s ourselves.
- Display is 600x600. Text is trimmed to about 200 chars, whitespace collapsed, `*`, backtick and `#` stripped.
- Back (two-finger temple tap) ends the display. We handle `.stopped` by dropping the dismiss helpers and calling `start()` again on the next reply.
- Inputs is Experimental/beta (CHANGELOG 1.0.0, `doc_inputs.txt`). Not publishable, dev and beta channels only. Setting is off by default, and the comment at `DisplayCardManager.swift:191` and the README say so.

## Check in Xcode (first, these may not compile)

1. **Package products.** After resolving, confirm `MWDATDisplay` and `MWDATInputs` show under Frameworks for the ClaudeVision target (both names exist in the BirdSpotter project, so they should).
2. **`deviceSelector?.activeDevice`** (`RayBanManager.swift:279`). Documented in `.cursor/rules/session-lifecycle.mdc` as a property on `AutoDeviceSelector`, but no sample uses it (they use `activeDeviceStream()`). Expected type `DeviceIdentifier?`. If it does not compile, use `session.device` (new in 1.0.0, `Device?`) and call `supportsDisplay()` on it, or track the id from the existing `activeDeviceStream()` loop (`:139`).
3. **`session.addDisplay()` return type** (`DisplayCardManager.swift:127`). Treated as non-optional like the DisplayAccess sample. (`addInputs` IS optional, `:206`.)
4. **`display.state`** (`:116`, `:156`, `:158`, `:163`). BirdSpotter reads `display.state != .started`, so it should exist. Cases used: `.started`, `.stopped`.
5. **`listen` closure type annotations** (`:129`, `:210`, `:213`) use `DisplayState`, `InputsState`, `InputsError`. If the SDK's closure type differs, drop the annotations like BirdSpotter does.
6. **Swift concurrency.** `FlexBox` is built and sent from `@MainActor` code like the DisplayAccess view model. If Xcode complains about sending a non-Sendable value into `display.send`, that is the spot. `Text`, `Button`, `Image` clash with SwiftUI, which is why `DisplayCardManager.swift` must not import SwiftUI.
7. **`event.source`** (`:224`). Doc says every `InputEvent` case exposes `source` directly. If not, use pattern matching like `case .select(let source, _)`.
8. **`InputsConfiguration(sources:consumeBack:)`** (`:205`) matches BirdSpotter's call. `consumeBack: false` so we never swallow the system Back gesture.
9. **DAM Info.plist key (resolved).** CHANGELOG for a later release says DAM is now always on and the `MWDAT.DAMEnabled` key is ignored, so no plist key is needed in 1.1.0. Nothing to do, just confirm Display starts.
10. **Versions.** Display glasses need firmware V130 and Meta AI V292 for SDK 1.1.0. The existing camera path already shows `datAppOnTheGlassesUpdateRequired`.
11. **Saved settings.** Check an upgrade from an older install keeps gateway host and tokens (custom decoder in `ClaudeConfig.swift:62`).

## Check on glasses

1. **Ray-Ban Meta / Oakley (no display):** run a normal chat. Console should print `[DisplayCard] Bound to session, device has display: false` and nothing else from `[DisplayCard]`. Audio and camera unchanged.
2. **Ray-Ban Display, setting on:** after a reply, a card ("Claude" label plus about 200 chars) appears while the audio plays and clears itself after about 20s. Two quick replies: second card replaces the first.
3. **Setting off:** toggle "Show replies in lens" off mid-session, the card clears and no new ones show. Toggle on again, next reply works (the `Display` object is reused, never re-added).
4. **Two-finger temple tap** (Back) while a card is up, then another reply: the card should come back (`display.start()` is called again at `DisplayCardManager.swift:156`).
5. **Glasses removed or hinges closed** during a reply: no crash, session `.stopped` runs `unbind()`.
6. **Mixed pairs.** `AutoDeviceSelector(wearables:)` in `RayBanManager.swift` has no display filter. With a Display pair and a plain Ray-Ban Meta both connected, it may pick the plain one and the card silently never shows. Not changed, because a display-only filter would break the camera on non-display pairs.
7. **Neural Band dismiss (dev builds only):** turn it on, get a reply, do a Neural Band select. The card should clear, and `[DisplayCard] Inputs state:` logs should go activating, active, deactivating. Which physical gesture becomes `select` is decided by the device, so if nothing happens that may be device behavior. The 20s auto clear still works.
8. **Release builds:** keep "Neural Band dismiss (beta)" off, and think about removing `MWDATInputs` from the target before submitting. I could not confirm whether just linking the module trips Meta's beta check.

## Behavior notes

- Inputs is only attached while a card is showing and removed when it clears (`stopNeuralBandDismiss`, `DisplayCardManager.swift:236`), so the input surfaces are free the rest of the time.
- I found no `removeDisplay` call to verify, so turning the setting off does not detach the capability, it just stops sending. The capability goes away with the session.
- `showReply` never awaits on the caller. The send runs in a `Task`, waits up to about 5s for the display to be ready, then gives up quietly.
