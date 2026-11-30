# THE VAULT 0.2.0 face models

THE VAULT checks **the person and their recorded facial expressions**. These three
models serve different purposes; expression coefficients alone cannot identify
a person.

| File | Role | License |
| --- | --- | --- |
| `face_detection_yunet_2023mar.onnx` | YuNet locates the face and five points used for alignment. | [MIT](licenses/YUNET-LICENSE.txt) |
| `face_recognition_sface_2021dec.onnx` | SFace generates the 128-value face identity embedding. | [Apache-2.0](licenses/SFACE-LICENSE.txt) |
| `face_landmarker.task` | MediaPipe supplies the facial landmarks and 52 expression coefficients. | [Apache-2.0](licenses/MEDIAPIPE-LICENSE.txt) |

From the project root, after installing the project dependencies, run:

```powershell
.\.venv\Scripts\python.exe scripts\download_models.py
```

On Linux/macOS, use `./.venv/bin/python scripts/download_models.py`.
The downloader verifies every file's SHA-256 before installing it. The inference
pipeline also checks the hashes before loading the models. Missing or changed
models cause a clear setup error; inference does not silently download or
substitute a different model.

## Exact sources and hashes

The two OpenCV files are pinned to OpenCV Zoo commit
`48b10fa505aeb51fbd127fc60a5c660040e823b7`. The MediaPipe bundle uses Google's
versioned float16 release `1`. The executable manifest is
[`vault_core/face_models.py`](../../vault_core/face_models.py).

- **YuNet**, 232,589 bytes: [model download](https://media.githubusercontent.com/media/opencv/opencv_zoo/48b10fa505aeb51fbd127fc60a5c660040e823b7/models/face_detection_yunet/face_detection_yunet_2023mar.onnx).
  SHA-256: `8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4`.
- **SFace**, 38,696,353 bytes: [model download](https://media.githubusercontent.com/media/opencv/opencv_zoo/48b10fa505aeb51fbd127fc60a5c660040e823b7/models/face_recognition_sface/face_recognition_sface_2021dec.onnx).
  SHA-256: `0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79`.
- **MediaPipe FaceLandmarker**, 3,758,596 bytes: [model download](https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task).
  SHA-256: `64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff`.

OpenCV's raw GitHub ONNX files are Git LFS pointers; the download links above
return the actual model binaries. Quantized SFace variants are different model
files and are not interchangeable with this manifest.

## Identical AI inference in the app and MATLAB

Both the server and [the paste-and-run MATLAB demo](../../matlab-engine/THE_VAULT_FACE_DEMO.m)
call [`vault_core/face_runtime.py`](../../vault_core/face_runtime.py).
They therefore use the same downloaded weights and Python/OpenCV/MediaPipe
inference implementation. MATLAB calls the project Python environment through
`pyenv`; it does not import these networks into MATLAB Deep Learning Toolbox.
The demo performs capture preparation and identity/expression matching natively
in MATLAB. This shared AI path does not, by itself, prove numerical equivalence
of separate MATLAB and Python scoring implementations.

SFace preprocessing follows OpenCV's `FaceRecognizerSF`:

1. Detect the face in the BGR image using YuNet.
2. Use `alignCrop` to align it to 112 by 112 pixels using the five detected points.
3. Call `feature`, which swaps BGR to RGB internally with scale 1 and zero mean.
4. L2-normalize the output embedding before cosine comparison.

Do **not** additionally apply `(pixels - 127.5) / 128`: that is not the external
preprocessing used by this SFace export. See the
[pinned OpenCV 4.11 implementation](https://github.com/opencv/opencv/blob/4.11.0/modules/objdetect/src/face_recognize.cpp).

MediaPipe receives RGB images and returns coefficients in model index order.
The zero-based indices used by the guided sequence are `25 = jawOpen`,
`44 = mouthSmileLeft`, and `45 = mouthSmileRight`; blink coefficients are
`9` and `10`. The matching MATLAB indices are one greater.
The [MediaPipe 0.10.21 source](https://github.com/google-ai-edge/mediapipe/blob/v0.10.21/mediapipe/tasks/cc/vision/face_landmarker/face_blendshapes_graph.cc)
defines these names. Keep versions and frame orientation consistent across
enrollment and verification.

Enrollment records one guided sequence: relax, smile, relax, open mouth, relax.
Unlock requires both the face identity and recorded expression pattern to pass
independent checks. Old expression/geometry-only templates require re-enrollment.
Thresholds are demo defaults, not measured false-accept or false-reject rates.
Ordinary RGB cameras, expression repetition, and the liveness prompts do not
provide certified resistance to photo/video replay or deepfakes.

## Upstream license texts and notices

The files in `licenses/` reproduce the upstream license texts without changes.
Keep these texts and source attributions with distributed model files.

- **YuNet:** Copyright (c) 2020 Shiqi Yu. The pinned model directory explicitly
  licenses its files under MIT.
  [Upstream license](https://github.com/opencv/opencv_zoo/blob/48b10fa505aeb51fbd127fc60a5c660040e823b7/models/face_detection_yunet/LICENSE)
  and [model README](https://github.com/opencv/opencv_zoo/blob/48b10fa505aeb51fbd127fc60a5c660040e823b7/models/face_detection_yunet/README.md).
- **SFace:** the pinned OpenCV Zoo model directory licenses its files under
  Apache-2.0.
  [Upstream license](https://github.com/opencv/opencv_zoo/blob/48b10fa505aeb51fbd127fc60a5c660040e823b7/models/face_recognition_sface/LICENSE)
  and [model README](https://github.com/opencv/opencv_zoo/blob/48b10fa505aeb51fbd127fc60a5c660040e823b7/models/face_recognition_sface/README.md).
- **MediaPipe:** the [FaceLandmarker documentation](https://developers.google.com/edge/mediapipe/solutions/vision/face_landmarker)
  links the [bundle model card](https://huggingface.co/litert-community/MediaPipe-FaceLandmarker),
  which identifies Apache-2.0 and the exact bundle hash above. Google's original
  [Blendshape V2 model card](https://storage.googleapis.com/mediapipe-assets/Model%20Card%20Blendshape%20V2.pdf)
  also explicitly states Apache-2.0. The included
  [upstream MediaPipe 0.10.21 license](https://github.com/google-ai-edge/mediapipe/blob/v0.10.21/LICENSE)
  contains the complete Apache text and its additional upstream source notice;
  retaining that notice does not imply the face bundle uses the unrelated text
  utility to which it refers.
