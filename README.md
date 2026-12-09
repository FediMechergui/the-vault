# THE VAULT

Your face **and** your recorded expressions unlock the vault. You enroll with one guided 6.5-second recording. To open it, follow a random blink or head-turn prompt and repeat the expression sequence. A successful match reveals the captioned meme **MECHNI FEHEM HATA CHY**.

## Download the 0.2.1 test release

| Device | Release asset |
| --- | --- |
| Windows 10/11 x64 PC | [Download the complete Windows server ZIP](https://github.com/FediMechergui/the-vault/releases/download/v0.2.1/the-vault-server-v0.2.1-windows-x64.zip) |
| Android 10+ phone with a front camera | [Download the side-by-side test APK](https://github.com/FediMechergui/the-vault/releases/download/v0.2.1/the-vault-face-test-v0.2.1.apk) |

Use both assets from the [v0.2.1 pre-release](https://github.com/FediMechergui/the-vault/releases/tag/v0.2.1). The Windows ZIP includes Python 3.11 x64, the Python packages and all three checksum-verified face models. The launcher runs the Python reference scorer locally, so you can test without installing MATLAB, Python or uv.

### Start the Windows server

1. Extract the **entire ZIP** into a new writable folder. Open the extracted folder containing `Start THE VAULT.cmd`.
2. If you want to carry over an existing local server's PC identity and accounts, **migrate before the first launch** using the instructions below. For a fresh test, continue to step 3.
3. Double-click **Start THE VAULT.cmd**. If prompted, complete the bundled Microsoft Visual C++ x64 prerequisite installer. Keep the terminal open while using the app. The terminal identifies the scorer as `python-reference`.
4. Join the phone and PC to the same reachable local network. If Windows Firewall blocks discovery or connection, open Administrator PowerShell in the extracted folder and run the following once.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\enable-lan.ps1
```

The firewall rules allow directly connected local subnets on TCP 8443 and UDP 5353. Windows N editions may need the Windows Media Feature Pack. Use Ctrl+C in the server terminal to stop the server. Start it again from the same folder to reuse its data.

### Record and verify on Android

Install the test APK alongside your existing Vault app. The test app has its own Android package and storage. Open **THE VAULT Face Test 0.2.1** (`dev.thevault.the_vault.face.cloudtest`), select your PC in **Settings**, and create a **fresh test profile with an unused pseudonym**, including when you migrated the server. Your original app retains its own credentials.

Allow camera access. Keep one face visible and follow **relax → smile with your mouth mostly closed → relax → open your mouth → relax**. Hold each pose until the prompt changes. Tap **Open my vault**, follow the liveness prompt, then repeat the sequence. If the preview works but recording stays disabled, turn on **Settings → Demonstration mode**. Look for **468 landmarks** and “Face and expressions tracked.” See the [device test and troubleshooting guide](TESTING.md).

### Optional migration before first launch

Stop the old local server cleanly with Ctrl+C and keep its folder as a backup. In PowerShell in the **newly extracted** folder, run the command below. Replace the example path with the old folder that contains `scripts\start.py`.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\migrate-local-data.ps1 -From 'D:\YOUR-OLD-SERVER\the-vault'
```

After migration, double-click **Start THE VAULT.cmd** in the new folder. Migration copies the local SQLite database, encryption settings, TLS certificates, server ID and any custom meme. It refuses to overwrite an initialized destination. If you already started the new server, stop it and extract another fresh copy for migration. Keep only one server running during the phone test. Accounts with recordings from the former face/body/hand workflow need a new face-and-expression recording. Docker volumes require a separate migration.

## Source setup and optional MATLAB backend

Use these steps for a **source checkout or GitHub source-code ZIP**. The prepackaged Windows server above is ready to launch. In PowerShell, open the source folder containing `scripts\setup.ps1`. If you need uv, install it with `winget install --id astral-sh.uv --exact` and reopen PowerShell. Setup creates a Python 3.11 environment, installs dependencies and downloads checksum-verified model weights.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1
& .\.venv\Scripts\python.exe .\scripts\start.py --local --backend python-reference
```

For the MATLAB Engine backend, use an activated desktop MATLAB version compatible with Python 3.11. The face scorer needs no additional toolbox or Compiler SDK. Run `matlabroot` in MATLAB, then supply the installation directory if discovery needs help.

```powershell
& .\.venv\Scripts\python.exe .\scripts\start.py --local --backend matlab-engine --matlab-root 'C:\Program Files\MATLAB\R2026b'
```

The source command `scripts/start.py` also supports `--backend auto`. Explicit `matlab-engine` mode reports a startup failure if MATLAB is unavailable. MATLAB Online Basic does not provide a desktop Engine installation. Firewall and phone pairing steps are the same as for the Windows bundle.

Project references include the [French specification, revision 2.0](docs/THE_VAULT_Cahier_des_charges_v2.0.pdf), the [paste-ready MATLAB demo](matlab-engine/THE_VAULT_FACE_DEMO.m) and the [original specification](The_Vaulte_Cahier_des_charges.pdf).

## Run the exact models directly from MATLAB

Complete the source setup above. Open [matlab-engine/THE_VAULT_FACE_DEMO.m](matlab-engine/THE_VAULT_FACE_DEMO.m), copy its entire contents into MATLAB's Command Window, or click Run. Select the project folder when prompted.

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
