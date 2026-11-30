from pathlib import Path
from urllib.request import urlopen
import hashlib
import json

MODEL_DIR = Path(__file__).resolve().parents[1] / "vision-py" / "models"
ZOO = "https://media.githubusercontent.com/media/opencv/opencv_zoo/48b10fa505aeb51fbd127fc60a5c660040e823b7/models"
MODELS = {
    "face_landmarker.task": {
        "source": "https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task",
        "sha256": "64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff"},
    "face_detection_yunet_2023mar.onnx": {
        "source": f"{ZOO}/face_detection_yunet/face_detection_yunet_2023mar.onnx",
        "sha256": "8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4"},
    "face_recognition_sface_2021dec.onnx": {
        "source": f"{ZOO}/face_recognition_sface/face_recognition_sface_2021dec.onnx",
        "sha256": "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79"},
}


def verified(models=MODEL_DIR):
    for name, metadata in MODELS.items():
        path = Path(models) / name
        if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != metadata["sha256"]:
            return False
    return True


def download(models=MODEL_DIR):
    target = Path(models)
    target.mkdir(parents=True, exist_ok=True)
    for name, metadata in MODELS.items():
        path = target / name
        if path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() == metadata["sha256"]:
            continue
        print(f"Downloading {name}", flush=True)
        temporary = path.with_suffix(".download")
        try:
            with urlopen(metadata["source"], timeout=60) as response, temporary.open("wb") as output:
                while chunk := response.read(1024 * 1024):
                    output.write(chunk)
            if hashlib.sha256(temporary.read_bytes()).hexdigest() != metadata["sha256"]:
                raise ValueError(f"Checksum mismatch for {name}; file was not installed")
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)
    (target / "manifest.json").write_text(json.dumps(MODELS, indent=2) + "\n", encoding="utf-8")
    return MODELS
