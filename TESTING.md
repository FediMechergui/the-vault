# Test THE VAULT 0.2.0

Use the matching app and server. Old app/server combinations do not implement face identity plus expressions. This guide separates automated checks from the phone trial that still needs to be performed.

THE VAULT Face uses a new signing key and Android app ID because the old key was lost. Install it alongside the old app, pair the PC, and create a fresh profile with an unused pseudonym. The old app and its data remain untouched.

## 1. Start the computer

From the extracted project folder, after installation:

```powershell
& .\.venv\Scripts\python.exe .\scripts\start.py --local --backend matlab-engine
```

If MATLAB is not installed, use `--backend python-reference` to try the same AI with the tested Python matcher. This is explicitly a non-MATLAB run.

Expected for MATLAB mode: the terminal identifies `matlab-engine`, the scorer starts successfully, and the gateway remains running. If MATLAB is elsewhere, add `--matlab-root 'PATH-PRINTED-BY-matlabroot'`. Keep the terminal open.

## 2. Connect the phone

Join the same reachable LAN. In Settings, choose your PC if necessary. Expected: a connected PC and a healthy server. The app should remain open after ten seconds and after repeated discovery attempts. If the PC appears but cannot connect, check that startup finished and run `scripts/enable-lan.ps1` once as Administrator.

## 3. Record once

Create a vault, give consent, and allow the camera. Existing accounts may instead be asked to update their recording. Keep one face visible in even lighting and follow **relax → smile → relax → open your mouth → relax**. Hold each pose until the prompt changes. Expected: one 6.5-second recording is saved and the app returns home. There is no body gesture, air signature or second enrollment take.

## 4. Open it

Tap Open vault. Complete the random blink/head-turn prompt first, return to a forward-facing relaxed position, then repeat the same five prompts. Expected: the same person and the recorded expressions both pass; the meme appears. Repeat three times to assess consistency. Report failures instead of lowering thresholds merely to get a successful demonstration.

## 5. Check that both are required

| Trial | Expected |
| --- | --- |
| Same person, same sequence | Opens when both measured matches pass |
| Different consenting person, correct sequence | Stays locked |
| Same person, no expressions | Quality retry, stays locked |
| Same person, reverse expression order | Quality retry, stays locked |
| Same person, distinctly different facial pattern while following the coarse prompts | Expression mismatch should stay locked; inspect results to evaluate sensitivity |
| Two people visible or changing people during enrollment | Rejects usable capture/enrollment |
| Face leaves view for more than 0.8 seconds | Quality retry, no unlock |
| Three scored identity/expression mismatches | Five-minute lockout |
| Stop/restart server | Fresh sessions needed, saved account and pairing retained |
| Move PC and phone together to a new reachable subnet | Discovery finds the same PC identity |

These tests establish observed behavior on your devices, not a population-level biometric accuracy claim. Also test glasses, ordinary lighting changes and modest pose changes. Record results before making claims about recognition quality. Liveness is basic and not certified replay protection.

## 6. MATLAB demo

Run all of `matlab-engine/THE_VAULT_FACE_DEMO.m` in desktop MATLAB after setup. Select the project folder. The webcam guides one enrollment and one verification using the exact same shared inference pipeline and native MATLAB matcher. No gateway is required. Q/Esc cancels and releases the camera. The template is kept in memory only.

To run automated native MATLAB checks:

```powershell
& .\.venv\Scripts\python.exe .\scripts\verify_matlab.py --matlab-root 'YOUR-MATLAB-ROOT'
```

Expected: every MATLAB test passes and all five Python/MATLAB parity scenarios agree, with maximum numerical difference below 1e-8. The report is `.local/matlab-face-validation.json`. A missing installation or licence is a failed prerequisite, never a successful MATLAB test. MATLAB is currently not installed on the development PC, so those native tests remain unexecuted.

## Automated checks

```powershell
& .\.venv\Scripts\python.exe -m pytest
& .\.venv\Scripts\python.exe .\scripts\verify_vision.py
```

The Python suite covers identity/expression independence, mixed identities, stale templates, malformed features, capture order, encryption, liveness, lockout, revocation, TLS, discovery and transport recovery. The inference smoke uses the official MediaPipe portrait fixture in memory. It verifies real model loading and output dimensions; a repeated still image does not measure phone latency, liveness or authentication accuracy.

From `mobile` with the pinned Flutter SDK:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The widgets test the new guided prompts, one-take commit, reenrollment routing, server compatibility and delayed/error response handling. Android discovery regression tests remain in `mobile/android/app/src/test`; run `gradlew.bat :app:testReleaseUnitTest` from `mobile/android` with the matching JDK/SDK.

## Troubleshooting

| Symptom | Next step |
| --- | --- |
| Python path is not recognized | Open the extracted project root and run `scripts/setup.ps1` |
| MATLAB not found | In MATLAB run `matlabroot`; pass that directory with `--matlab-root` |
| Licence error | Activate desktop MATLAB as the same Windows user; the app cannot supply a licence |
| Models missing/checksum error | Run `.venv\Scripts\python.exe scripts/download_models.py` |
| Old workflow message | Update both the APK and the complete server to 0.2.0 |
| Identity changed/certificate error | Restore the original certificates and `.local/server-id`; do not delete pairing files |
| Follow the expressions error | Fully relax between poses, smile with your mouth mostly closed, then open your mouth on its prompt |
| Too few samples/tracking gap | Improve lighting, move closer, keep the phone steady; inspect PC CPU load and the terminal |
| Temporary tracking error | A later valid frame clears it automatically; a persistent error needs a fresh take |
| PC takes over 12 seconds to answer | Return and start a fresh take; check the running server and network before retrying |
| Old and new apps both appear | Expected: THE VAULT Face has a separate app ID because the old signing key was lost |
| New APK says signature mismatch | Ensure it is the official new THE VAULT Face package; never uninstall the old app just to work around this |
| MATLAB already loaded another Python | Restart MATLAB, then run the demo first |

For a failed trial, record the phone model, Android version, app version, server version, the exact displayed message and whether the preview remains visible. Do not post biometric feature dumps, raw face video or private keys in an issue.

## Evidence limits for this change

On 30 November 2026: **56 Python tests, 16 Flutter tests and four Android discovery tests passed**, Flutter analysis reported no issues, and a real local TLS/gRPC smoke test passed with the explicit Python reference scorer. Migration was checked for correct copying, preservation of the old folder and refusal to overwrite an initialized destination. Native MATLAB is not included in those pass counts.

Real shared model inference has run successfully on an official public still image (about 96 ms warm median on this PC during a concurrent Android build; see `docs/vision-smoke.json`). The MATLAB source and cross-language verifier are implemented, but native MATLAB execution remains unverified because MATLAB is not installed on this PC. The Vivo Y04 camera/network trial has not been performed in this workspace. A build or synthetic test alone does not establish that trial's success.
