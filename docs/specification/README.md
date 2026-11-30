# Revised specification: source and build

[The current French specification](../THE_VAULT_Cahier_des_charges_v2.0.pdf) is document revision **2.0**, describing the **0.2.0 / Android build 4** face-only workflow. One guided recording enrolls the person's identity and expressions; both must match to unlock. Its twelve pages cover the changed requirements, exact models and thresholds, local installation, LAN pairing, migration, the paste-ready MATLAB demo, privacy, simple tests and the limits of the available evidence.

The [18-page initial PDF](../../The_Vaulte_Cahier_des_charges.pdf), [edition 1.1](../THE_VAULT_Cahier_des_charges_v1.1.pdf) and [edition 1.3](../THE_VAULT_Cahier_des_charges_v1.3.pdf) remain unchanged as historical records. They describe an earlier scope. Revision 2.0 explicitly distinguishes implementation from native MATLAB validation, physical-phone testing and release publication; those are not inferred from a PDF build or a synthetic test. MATLAB is not installed in the validation environment, so the new native path remains unverified.

The test app is **THE VAULT Face**, Android ID `dev.thevault.the_vault.face`, signed with a new private key because the original key is lost. It installs alongside the old app. It needs fresh PC pairing and a new profile with an unused pseudonym; it cannot import the old app's private credentials. Server migration preserves existing server accounts and certificates, which is a separate matter from phone credentials.

## Edit and regenerate

Edit [specification-v2.0.json](specification-v2.0.json), the UTF-8 content source. Each entry is one logical page; a generated cover precedes them. Supported blocks are paragraphs, headings, tables, bullets, commands, notes, the linked table of contents, and a vector architecture diagram. Paragraphs containing links may use ReportLab `<link href="https://example.com">label</link>` markup. Cover text and the face-only architecture label are selected from the source metadata; explicitly passing an older source keeps its historical cover wording.

From the repository root, use a separate environment so document dependencies do not affect the running app:

```powershell
uv venv --python 3.11 .tools/docs-venv
uv pip install --python .tools/docs-venv/Scripts/python.exe -r docs/requirements.txt
.tools/docs-venv/Scripts/python.exe scripts/build_specification.py
```

On macOS/Linux, replace `.tools/docs-venv/Scripts/python.exe` with `.tools/docs-venv/bin/python`. The default output is `docs/THE_VAULT_Cahier_des_charges_v2.0.pdf`. The generator uses bundled DejaVu fonts, creates internal navigation and PDF bookmarks, and fails if a page overflows. Once document dependencies are installed, generation needs no MATLAB, network connection or private server credentials. `--source` and `--output` allow explicit paths. The font licence is included in [LICENSE_DEJAVU](../fonts/LICENSE_DEJAVU); the unmodified fonts come from [Matplotlib's font distribution](https://github.com/matplotlib/matplotlib/tree/main/lib/matplotlib/mpl-data/fonts/ttf).

## Review the result

Render and inspect all 12 pages, especially tables, commands and the architecture diagram. Check page count, text presence, links, outlines and text boundaries. A minimal rendering command, when Poppler is installed, is:

```powershell
New-Item -ItemType Directory -Force .local/pdf-review | Out-Null
pdftoppm -r 110 -png docs/THE_VAULT_Cahier_des_charges_v2.0.pdf .local/pdf-review/page
```

Revision 2.0 was built with overflow checks and all pages were visually reviewed. Its latest timing claim comes from [the vision smoke report](../vision-smoke.json): repeated public still-image inference during a concurrent Android build, with a 96.20 ms median and 208.89 ms p95. This is not phone-to-PC latency, and machine load affects the result. The native MATLAB test runner writes a new report only when an actual MATLAB execution succeeds. Check the current [test guide](../../TESTING.md) after functional changes; historical evidence for 0.1.x does not establish validation of 0.2.0.

Keep [README.md](../../README.md) and [TESTING.md](../../TESTING.md) consistent with the PDF. Do not change a test from "pending" to "verified" without evidence and conditions. Preserve the original document and do not publish `.env`, certificates/private keys, licences, signing material, account databases or biometric captures. Keep the new signing-key backup private. The document describes a test release being prepared; it does not assert that the public release upload is complete.
