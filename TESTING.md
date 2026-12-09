# Test THE VAULT 0.2.1

Download `the-vault-server-v0.2.1-windows-x64.zip` for the Windows PC and `the-vault-face-test-v0.2.1.apk` for Android. The phone and PC must be on the same reachable local network. [GitHub pre-release assets](https://github.com/FediMechergui/the-vault/releases/tag/v0.2.1)

## 1. Start the Windows x64 bundle

Extract the entire server ZIP into a fresh writable folder. **Before first launch**, decide whether you want to bring over an existing local SQLite account database and trusted PC identity. To migrate, stop the old server and run the migration from the newly extracted folder. For a fresh test, go directly to the launcher. [Migration instructions](README.md#optional-migration-before-first-launch)

Double-click **Start THE VAULT.cmd**. Complete the bundled Microsoft Visual C++ x64 installer if prompted and leave the terminal open. Look for `THE VAULT scoring: python-reference`. The included Python runtime and model weights run face detection, facial landmarks and identity matching locally. MATLAB is optional. Developers using a source checkout can follow the [source setup and MATLAB Engine instructions](README.md#source-setup-and-optional-matlab-backend).

## 2. Connect the test app

Install the test APK alongside the existing app. Open **THE VAULT Face Test 0.2.1**, which uses Android package `dev.thevault.the_vault.face.cloudtest` and separate local storage. Select your PC under **Settings**, then create a test profile with an unused pseudonym. This also applies if you copied an existing server database.

If the PC appears but the connection fails, wait for startup to finish. If Windows Firewall blocks the connection or discovery, run `scripts\enable-lan.ps1` once from Administrator PowerShell in the extracted server folder. [Exact firewall command](README.md#start-the-windows-server)

## 3. Record once

Consent to processing and grant camera permission. In Settings, turn on **Demonstration mode** if you want to see the landmark count. With one face in view, look for **468 landmarks** and the message **Face and expressions tracked**. Start the 6.5-second recording. Follow **relax → smile with your mouth mostly closed → relax → open your mouth → relax**, holding each pose until the prompt changes. After enrollment succeeds, the app returns home.

## 4. Open it

Tap **Open my vault**. Complete the random blink or head-turn prompt, return to a forward-facing relaxed position, then repeat the five prompts. The meme appears when both the person and the expression sequence match. Repeat three times and record how many trials opened the vault. Keep the default thresholds for these comparisons.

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

For this optional test, complete the [source setup](README.md#source-setup-and-optional-matlab-backend) and run all of `matlab-engine/THE_VAULT_FACE_DEMO.m` in licensed desktop MATLAB. Select the project folder. The webcam guides one enrollment and one verification using the exact same shared inference pipeline and native MATLAB matcher. No gateway is required. Q/Esc cancels and releases the camera. The template is kept in memory only.

To run automated native MATLAB checks:

```powershell
& .\.venv\Scripts\python.exe .\scripts\verify_matlab.py --matlab-root 'YOUR-MATLAB-ROOT'
```

Expected: every MATLAB test passes and all five Python/MATLAB parity scenarios agree, with maximum numerical difference below 1e-8. The report is `.local/matlab-face-validation.json`. A missing installation or licence is a failed prerequisite, never a successful MATLAB test. MATLAB is currently not installed on the development PC, so those native tests remain unexecuted.

## Automated checks

From a source checkout with its Python environment and models installed, run the following commands.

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
| The camera preview works but Record stays disabled | Under Settings, enable Demonstration mode and return to capture. Look for **468 landmarks** and “Face and expressions tracked.” If the count stays at zero, follow the tracking message under the preview. For a cropped face, center it and step back until the whole face fits. |
| Landmarks appear, but the take is rejected | Read the tracked-frame count and the reason shown at the end. If the expression sequence failed, watch the live label change to relaxed → smile → relaxed → mouth open → relaxed. Hold the smile with your mouth mostly closed. “Between poses” counts as a transition. |
| `runtime\python.exe` is missing from the Windows bundle | Extract the complete Windows x64 **release asset** again and launch from the extracted folder. GitHub’s source-code ZIP uses the separate source setup. |
| MATLAB missing on this PC | Double-click the Windows bundle’s launcher to use the Python scorer. For an explicit MATLAB Engine test, install and activate a compatible desktop MATLAB release first. |
| Licence error | Activate desktop MATLAB as the same Windows user; the app cannot supply a licence |
| Models missing or checksum error | For the Windows bundle, extract a fresh copy of the complete release ZIP. In a source checkout, run `.venv\Scripts\python.exe scripts/download_models.py`. |
| Old workflow message | Start the server from the extracted 0.2.1 bundle and open THE VAULT Face Test 0.2.1 on the phone. |
| Identity changed/certificate error | Restore the original certificates and `.local/server-id`; do not delete pairing files |
| Follow the expressions error | Fully relax between poses, smile with your mouth mostly closed, then open your mouth on its prompt |
| Too few samples/tracking gap | Improve lighting, move closer, keep the phone steady; inspect PC CPU load and the terminal |
| Temporary tracking error | A later valid frame clears it automatically; a persistent error needs a fresh take |
| PC takes over 12 seconds to answer | Return and start a fresh take; check the running server and network before retrying |
| Multiple Vault apps appear | Open THE VAULT Face Test 0.2.1 for this trial. Android keeps its profile separate from existing installations. |
| Android reports a signature mismatch | Check the APK filename and the existing package ID. Include Android’s exact message when reporting the issue. Keep your existing installation and its saved profile. |
| MATLAB already loaded another Python | Restart MATLAB, then run the demo first |

For a failed trial, record the phone model, Android version, app version, server version, the exact displayed message and whether the preview remains visible. Do not post biometric feature dumps, raw face video or private keys in an issue.

## Evidence limits for this change

In the cloud, the Python reference server received a public test portrait over TLS and WebSocket and processed it with the real vision service. With a well-lit face against a dark background, the original server returned zero landmarks and “Find a brighter spot.” The patched server returned 468 landmarks for the same JPEG. A blank frame returned zero. Repeating the portrait for a 6.5-second enrollment tracked all 68 frames in the final run and produced the expected expression-sequence rejection. The automated inference check in `scripts/verify_vision.py` includes a dark-background case.

The patched Python suite passed 67 tests. Flutter analysis passed, 17 native-runtime tests passed, and all three frame encoder tests passed in Chromium. Android-style YUV frames with padded rows and 90° and 270° sensor rotations also passed through the Dart encoder and real models. The Flutter JavaScript release ran in Chromium with the public portrait as its camera input. The capture screen received four consecutive quality-positive responses containing 468 landmarks apiece. Physical phone capture, live-person enrollment and native MATLAB execution remain unverified.

On 30 November 2026: **56 Python tests, 16 Flutter tests and four Android discovery tests passed**, Flutter analysis reported no issues, and a real local TLS/gRPC smoke test passed with the explicit Python reference scorer. Migration was checked for correct copying, preservation of the old folder and refusal to overwrite an initialized destination. Native MATLAB is not included in those pass counts.

Real shared model inference has run successfully on an official public still image (about 96 ms warm median on this PC during a concurrent Android build; see `docs/vision-smoke.json`). The MATLAB source and cross-language verifier are implemented, but native MATLAB execution remains unverified because MATLAB is not installed on this PC. The Vivo Y04 camera/network trial has not been performed in this workspace. A build or synthetic test alone does not establish that trial's success.
