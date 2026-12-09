# THE VAULT

Your face **and** your recorded expressions unlock the vault. Version 0.2.0 replaces the former face/body/hand ritual with **one guided face recording**. The vault still reveals the captioned meme: **MECHNI FEHEM HATA CHY**.

## What changed

1. Create an account and consent to camera processing.
2. Record once for 6.5 seconds: **relax → smile → relax → open your mouth → relax**.
3. To open the vault, complete a short random blink/head-turn prompt, then repeat the recording.
4. **Both the person and expression sequence must match.** A good expression match cannot compensate for a different person.

Body gestures, air signatures, layer selection and randomized layer order are removed from the app and public service endpoints. Existing accounts and PC pairing are retained when their local data is preserved. Old recordings must be replaced once: they did not contain the new identity embeddings.

This is a local biometric demonstration, not a certified anti-spoof lock. The expression and liveness checks do not prove resistance to photos, video replay or synthetic faces. Read [TESTING.md](TESTING.md) for the distinction between automated tests and a real phone trial.

## Downloads and compatibility

Source: [FediMechergui/the-vault](https://github.com/FediMechergui/the-vault). Download the matching files from the [v0.2.0 test release](https://github.com/FediMechergui/the-vault/releases/tag/v0.2.0): `the-vault-v0.2.0.apk` for Android and `the-vault-server-v0.2.0.zip` for the PC. **Version 0.2.0 requires the matching server and app**; v0.1.x APKs do not implement this workflow. The new app explicitly rejects an old server.

**Install as THE VAULT Face.** The original signing key was lost, so this version uses a new private release key and Android ID `dev.thevault.the_vault.face`. It installs alongside the old THE VAULT app without removing that app or its data. Pair your PC and create a **new profile with an unused pseudonym** in THE VAULT Face; the old phone credentials cannot be imported automatically. Future updates to this new app must retain its new signing key.

- [Revised French specification, revision 2.0](docs/THE_VAULT_Cahier_des_charges_v2.0.pdf)
- [Paste-ready MATLAB demo](matlab-engine/THE_VAULT_FACE_DEMO.m)
- [Simple testing and troubleshooting](TESTING.md)
- [Original 18-page specification](The_Vaulte_Cahier_des_charges.pdf) (historical)

## Requirements

| Component | Requirement |
| --- | --- |
| Phone | Android 10+, front camera, camera permission |
| Computer | Windows instructions below. The Python reference scorer runs without MATLAB. |
| MATLAB (optional) | For the MATLAB demo or Engine backend, an activated desktop release supporting Python 3.11 (R2023b or newer for the demo) |
| MATLAB add-ons | **No additional toolbox or Compiler SDK is needed for the face-only scorer** |
| Python | Separate Python 3.11 environment, created by setup |
| Network | Phone and PC on a reachable LAN; TCP 8443 and multicast UDP 5353 |
| Downloads | Internet for dependencies, three model weights and any MATLAB activation required |

The computer uses its own MATLAB licence. No licence is copied or shared with the phone. MATLAB Online Basic is not a desktop Engine installation. Docker, Flutter and Android Studio are unnecessary to run a released APK with the local server.

## Try it without MATLAB installed

The full face identity/expression AI runs on the PC using the same model weights in either mode. Once setup is complete, double-click `Start THE VAULT.cmd`. It selects the Python scorer when MATLAB is absent. To select Python explicitly:

```powershell
& .\.venv\Scripts\python.exe .\scripts\start.py --local --backend python-reference
```

This mode has been tested here. It does not claim to execute MATLAB. Once desktop MATLAB is installed and activated, use `--backend matlab-engine` instead. The MATLAB source and paste-ready demo remain included; native MATLAB validation is still pending.

## Windows: first installation

Extract the complete source ZIP, open its `the-vault` folder in PowerShell, and check:

```powershell
Get-Item .\README.md, .\scripts\setup.ps1
```

Install uv if `uv --version` does not work, then reopen PowerShell:

```powershell
winget install --id astral-sh.uv --exact
```

Install the server dependencies and the checksum-verified face models:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1
```

If you choose the MATLAB scorer, open desktop MATLAB, finish activation, and run `matlabroot` to find its installation folder. The server starts its own private Engine session.

From an **Administrator PowerShell**, in the project folder, allow the local network once:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\enable-lan.ps1
```

The rule applies to directly connected local subnets on all network profiles. It does not open the app to the entire Internet or provide automatic discovery across routed VLANs.

Return to a normal PowerShell in the project folder and start:

```powershell
& .\.venv\Scripts\python.exe .\scripts\start.py --local --backend auto
```

If MATLAB discovery needs help, append the path printed by `matlabroot`:

```powershell
& .\.venv\Scripts\python.exe .\scripts\start.py --local --backend matlab-engine --matlab-root 'C:\Program Files\MATLAB\R2026b'
```

That example path must be replaced if your installation differs. Keep the terminal open. Explicit `matlab-engine` mode stops if MATLAB fails; it never quietly substitutes Python.

On the phone, join the same LAN, open the matching app, and select the PC under Settings if it is not selected automatically. Create your vault, allow the camera, and follow the five prompts once. Tap **Open vault**, complete the liveness prompt, and repeat the expressions.

**Every later run needs only the start command.** Stop with Ctrl+C. If `.venv\Scripts\python.exe` is missing, run setup from the correct extracted folder first; merely changing slash direction does not install Python.

## Upgrade without losing pairing or accounts

Stop the old server with Ctrl+C. Keep its folder as a backup. Do not delete `.env`, `infra/certs`, `.local/vault.db` or `.local/server-id`; together they preserve encryption, account credentials and the PC identity trusted by the app.

For a Git checkout with no local source edits, update the checkout and run `scripts/setup.ps1` again. For an extracted ZIP, extract the new version into a **fresh folder**, then run this **before setup**, from that new folder:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\migrate-local-data.ps1 -From 'D:\YOUR-OLD-SERVER\the-vault'
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1
& .\.venv\Scripts\python.exe .\scripts\start.py --local --backend auto
```

The migration copies local data without changing the old installation and refuses to overwrite an initialized destination. It supports local SQLite installations; Docker volume migration is separate. Use the actual old folder path. The older three-file `update-capture-server.ps1` patch does **not** upgrade to 0.2.0.

Install the new signed THE VAULT Face APK alongside the old app, pair your PC, and create a fresh profile with an unused pseudonym. Because the old key is lost, 0.2.0 cannot update the old Android package or read its saved credentials. Existing server accounts remain available to their original credentials; the server migration never deletes them. Historical body/hand templates remain encrypted and unused until account deletion; they can never unlock the new workflow.

## Run the exact models directly from MATLAB

Complete setup once. Open [matlab-engine/THE_VAULT_FACE_DEMO.m](matlab-engine/THE_VAULT_FACE_DEMO.m), copy its entire contents into MATLAB's Command Window, or click Run. Select the project folder when prompted.

The script configures the project's Python 3.11 environment, opens the PC webcam, guides one enrollment, then guides one verification. Press Q or Esc in the camera window to cancel. A busy/missing webcam produces a clear error; the camera is released on exit. To choose another webcam, change `vaultCameraIndex` from 0 to 1.

**Exact model means the same pinned weights, alignment, JPEG preprocessing and inference functions.** Both the server and MATLAB demo import `vault_core.face_runtime`: YuNet detects/aligns the face, SFace produces a normalized 128-value identity embedding, and MediaPipe provides 52 facial blendshape values. MATLAB's preparation and matching run natively in `matlab-engine/src`, including identity cosine gates and expression DTW. This is intentionally a shared Python inference bridge, not a separately converted or approximated MATLAB neural network. The demo does not call the running gateway or need a phone.

The template stays in memory during that demonstration. It does not save photos, video or a reusable biometric file. If MATLAB already loaded another Python environment, restart MATLAB and run the script first. Python 3.11 support is listed in [MathWorks' compatibility table](https://www.mathworks.com/support/requirements/python-compatibility.html).

## Models and decision rule

| Stage | Fixed asset / operation |
| --- | --- |
| Face detection and alignment | OpenCV YuNet 2023mar, exactly one detected face; SFace `alignCrop` |
| Person identity | OpenCV SFace 2021dec, L2-normalized 128-value embeddings |
| Expressions | MediaPipe Face Landmarker float16 version 1, 52 blendshapes |
| Sequence quality | Sustained neutral, smile, neutral, mouth-open, neutral in that order |
| Temporal match | 12 selected expression channels; 96-point resampling, quadratic smoothing, 64-point DTW with 10% band |
| Acceptance | Identity centroid similarity ≥ 0.45; every retained frame similarity ≥ 0.363; expression distance ≤ 0.12; combined score ≥ configured minimum (default 0.8) |

Enrollment additionally requires pairwise identity similarity ≥ 0.45 across all retained frames, preventing an enrollment assembled from two different people. Captures require at least 20 finite samples spanning 5–8 seconds, no gap above 0.8 seconds, and one consistent model version. See [face.py](vault_core/face.py) for the exact contract.

The fixed thresholds are demonstration defaults, **not measured false-accept or false-reject rates**. One recording cannot estimate between-session variation. A minimum score above 0.8 makes acceptance stricter. Dependencies are pinned; model SHA-256 values are fixed in [face_models.py](vault_core/face_models.py), checked during download and before inference. Model sources and notices are in [model documentation](vision-py/models/README.md).

## Data, services and configuration

Camera frames are sent over pinned TLS to the selected PC and discarded after inference. The server keeps derived features briefly for the capture; saved templates are AES-GCM encrypted with the local `.env` key. Raw camera frames are not written to files. Debug logs must not contain images, embeddings or credentials.

Local mode uses SQLite and in-memory sessions. Gateway TCP 8443 is LAN-facing; vision gRPC 50051 and scoring HTTPS 9910 bind to loopback. Discovery advertises the PC identity and certificate fingerprint through `_thevault._tcp.local.`. After first pairing, a changed certificate is rejected; moving the PC to another reachable subnet preserves its identity. The first pairing assumes a trusted local network.

Three scored mismatches lock the account for five minutes. Poor-quality captures can be retried without counting as scored mismatches. Sessions expire after ten minutes; an unlock token expires after fifteen minutes. Delete account in Settings to remove its templates and attempts and invalidate its credentials. The reveal's partner counters are explicitly fictional satire.

Keep `.env`, private certificates, `.local` and signing keys out of GitHub. Administrator APIs retain their existing `X-Admin-Key` protection. Optional Docker configuration and legacy offline body/hand mathematical fixtures remain in the source for historical reference; this version's public recognition workflow is face-only.

## Developers and verification

```powershell
& .\.venv\Scripts\python.exe -m pytest
& .\.venv\Scripts\python.exe .\scripts\verify_vision.py
& .\.venv\Scripts\python.exe .\scripts\verify_matlab.py --matlab-root 'YOUR-MATLAB-ROOT'
```

`verify_vision.py` uses an official public test fixture, not your camera. `verify_matlab.py` runs native MATLAB unit tests and numerical/decision parity checks against Python; it writes a report only after success. The new MATLAB functions have **not yet been executed on this restored workspace**, because MATLAB is not installed on this PC. Earlier v0.1.x MATLAB reports are historical evidence, not validation of this version.

Flutter's pinned revision is recorded in `.github/workflows/android.yml`. From `mobile`, run `flutter pub get`, `flutter analyze`, `flutter test`, then `flutter build apk --release`. A release build without private signing configuration uses a development key and must not be presented as a published APK. The maintainer must privately back up `.local/android-signing` (or its private backup ZIP), including the keystore and password file. Never upload these to GitHub. The public release includes only the signed APK, not the private signing material.

Read [TESTING.md](TESTING.md) for the required real-person checks before using this as a live demonstration.
