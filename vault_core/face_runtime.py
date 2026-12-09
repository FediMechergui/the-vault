"""Identical AI inference for the server and MATLAB's Python bridge.

YuNet finds one face; OpenCV alignCrop/feature runs SFace without extra pixel
normalization. MediaPipe supplies 52 expression coefficients in model index order.
No images are saved and models are never downloaded implicitly.
"""
import io
import json
from pathlib import Path
import secrets
import time
import cv2
import mediapipe as mp
import numpy as np
from PIL import Image
from .face import FACE_MODEL, expression_pose, prepare_face
from .face_models import MODEL_DIR, verified
from .signals import LandmarkFilter


def same_face_region(points, box, width, height):
    """Require both detectors to describe the same face, before combining models."""
    xy = np.asarray(points)[:, :2] * [width, height]
    lo, hi = xy.min(axis=0), xy.max(axis=0)
    x, y, w, h = box[:4]
    box_lo, box_hi = np.array([x, y]), np.array([x + w, y + h])
    overlap = np.maximum(0, np.minimum(hi, box_hi) - np.maximum(lo, box_lo)).prod()
    union = (hi - lo).prod() + w * h - overlap
    offset = np.linalg.norm((lo + hi - box_lo - box_hi) / 2)
    return bool(union > 0 and overlap / union >= .3 and offset <= .35 * max(w, h))


class FacePipeline:
    def __init__(self, models=None):
        models = Path(models or MODEL_DIR)
        if not verified(models):
            raise ValueError("Face models missing or changed; run scripts/download_models.py")
        self.detector = cv2.FaceDetectorYN.create(str(models / "face_detection_yunet_2023mar.onnx"), "", (320, 320), 0.85)
        self.recognizer = cv2.FaceRecognizerSF.create(str(models / "face_recognition_sface_2021dec.onnx"), "")
        options = mp.tasks.vision.FaceLandmarkerOptions(
            base_options=mp.tasks.BaseOptions(model_asset_path=str(models / "face_landmarker.task")),
            running_mode=mp.tasks.vision.RunningMode.VIDEO, num_faces=2, output_face_blendshapes=True)
        self.landmarker = mp.tasks.vision.FaceLandmarker.create_from_options(options)
        self.filter = LandmarkFilter()
        self.last_timestamp = -1

    def extract(self, jpeg, timestamp):
        timestamp = int(timestamp)
        if timestamp <= self.last_timestamp:
            raise ValueError("Timestamp must increase")
        self.last_timestamp = timestamp
        with Image.open(io.BytesIO(jpeg)) as header:
            if header.format != "JPEG" or max(header.size) > 1280 or min(header.size) < 100:
                raise ValueError("Expected a JPEG frame up to 1280 pixels")
        bgr = cv2.imdecode(np.frombuffer(jpeg, np.uint8), cv2.IMREAD_COLOR)
        if bgr is None:
            raise ValueError("Invalid JPEG")
        h, w = bgr.shape[:2]
        self.detector.setInputSize((w, h))
        _, faces = self.detector.detect(bgr)
        if faces is None or len(faces) == 0:
            if np.mean(bgr) < 22:
                return self._quality("Find a brighter spot")
            return self._quality("Bring your face into frame")
        if len(faces) != 1:
            return self._quality("Only one person should be in frame")
        x, y, fw, fh = faces[0, :4]
        if x < 0 or y < 0 or x + fw > w or y + fh > h:
            return self._quality("Center your face and step back until your whole face is in frame")
        if min(fw, fh) < 70:
            return self._quality("Move closer to the camera")
        face_pixels = bgr[int(y):int(np.ceil(y + fh)), int(x):int(np.ceil(x + fw))]
        # A dark background alone should never discard a lit face. For scenes
        # that passed the original cutoff, let the landmark and identity models run.
        if np.mean(face_pixels) < 22 and np.mean(bgr) < 22:
            return self._quality("Find a brighter spot")
        rgb = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
        result = self.landmarker.detect_for_video(mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb), timestamp)
        if len(result.face_landmarks) != 1 or not result.face_blendshapes:
            return self._quality("Keep one clear face in frame")
        raw_points = np.array([[p.x, p.y, p.z] for p in result.face_landmarks[0][:468]])
        if not same_face_region(raw_points, faces[0], w, h):
            return self._quality("Face detectors disagree; stay alone and face the camera")
        aligned = self.recognizer.alignCrop(bgr, faces[0])
        embedding = self.recognizer.feature(aligned).reshape(-1).astype(float)
        norm = np.linalg.norm(embedding)
        if not np.isfinite(embedding).all() or norm < 1e-8:
            return self._quality("Face identity is not clear; try brighter light")
        embedding /= norm
        points = self.filter.update(raw_points)
        blends = sorted(result.face_blendshapes[0], key=lambda b: b.index)
        if len(blends) != 52 or [b.index for b in blends] != list(range(52)):
            raise ValueError("Unexpected expression model output")
        features = [float(b.score) for b in blends]
        blink = min(features[9], features[10])
        center = (points[234] + points[454]) / 2
        width = np.linalg.norm(points[234] - points[454])
        pose = expression_pose(features)
        gesture = "blink" if pose == "relaxed" and blink > .55 else pose or "between poses"
        return {"quality": True, "message": "Face and expressions tracked", "landmarks": points.tolist(),
                "features": features, "identity": embedding.tolist(), "model": FACE_MODEL,
                "blink": blink, "yaw": float(-(points[1, 0] - center[0]) / max(width, 1e-5)),
                "depth_ok": bool(np.ptp(points[:, 2]) > .015), "gesture": gesture}

    def _quality(self, message):
        self.filter.update(None)
        return {"quality": False, "message": message, "landmarks": []}

    def close(self):
        self.landmarker.close()


def capture_webcam_json(camera_index=0, duration_ms=6500, liveness=False):
    """Guided webcam capture for MATLAB; Q/Esc cancels. Returns features only."""
    from gateway.app.state import observe_liveness
    pipeline = FacePipeline()
    camera = cv2.VideoCapture(int(camera_index))
    window = "THE VAULT - face and expressions (Q to cancel)"
    capture = {"times": [], "values": [], "identity": [], "model": FACE_MODEL}
    state = {"live_challenge": secrets.choice(["blink_twice", "turn_left", "turn_right"]),
             "live_count": 0, "live_closed": False, "live_centered": False}
    live_done = not bool(liveness)
    ready_since = None
    started = None
    overall = time.monotonic()
    last_timestamp = -1
    try:
        if not camera.isOpened():
            raise ValueError("Cannot open the webcam; close other camera apps")
        while time.monotonic() - overall < 90:
            ok, frame = camera.read()
            if not ok:
                raise ValueError("Webcam frame unavailable")
            h, w = frame.shape[:2]
            ratio = min(1.0, 640 / max(h, w))
            frame = cv2.resize(frame, (int(w * ratio), int(h * ratio)))
            timestamp = max(last_timestamp + 1, int(time.monotonic() * 1000))
            last_timestamp = timestamp
            jpeg = cv2.imencode(".jpg", frame, [cv2.IMWRITE_JPEG_QUALITY, 70])[1].tobytes()
            data = pipeline.extract(jpeg, timestamp)
            now = time.monotonic()
            if not live_done:
                prompt = {"blink_twice": "Blink twice", "turn_left": "Face center, then turn left", "turn_right": "Face center, then turn right"}[state["live_challenge"]]
                if data["quality"]:
                    live_done = observe_liveness(state, data)
            elif started is None:
                if not data["quality"]:
                    ready_since = None
                else:
                    ready_since = ready_since or now
                countdown = 3 - (now - ready_since) if ready_since else 3
                prompt = f"Relax. Recording starts in {max(1, int(countdown + 1))}"
                if ready_since and countdown <= 0:
                    started = now
            else:
                elapsed = (now - started) * 1000
                prompt = "Relax"
                if 1500 <= elapsed < 3000:
                    prompt = "Smile with your mouth mostly closed"
                elif 4000 <= elapsed < 5500:
                    prompt = "Open your mouth"
                if elapsed >= int(duration_ms):
                    break
                if data["quality"]:
                    capture["times"].append(timestamp)
                    capture["values"].append(data["features"])
                    capture["identity"].append(data["identity"])
            if not data["quality"]:
                prompt = data["message"]
            cv2.putText(frame, prompt, (12, 28), cv2.FONT_HERSHEY_SIMPLEX, .65, (70, 255, 140), 2)
            cv2.imshow(window, frame)
            if cv2.waitKey(1) & 0xFF in (27, ord("q")):
                raise ValueError("Capture cancelled")
            if cv2.getWindowProperty(window, cv2.WND_PROP_VISIBLE) < 1:
                raise ValueError("Capture cancelled")
            time.sleep(.03)
        else:
            raise ValueError("Camera preparation timed out; try again")
        prepare_face(capture)
        return json.dumps(capture)
    finally:
        camera.release()
        pipeline.close()
        try:
            cv2.destroyWindow(window)
        except cv2.error:
            pass
