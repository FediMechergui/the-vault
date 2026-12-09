"""Versioned person AND expression matching contract, shared with MATLAB.

Thresholds are conservative demo defaults, not calibrated biometric error rates.
One enrollment cannot estimate between-session variance: never learn a threshold
from that one recording or let a strong expression compensate for a wrong face.
"""
from __future__ import annotations

import numpy as np
from .signals import matrix, resample, smooth, dtw

FACE_MODEL = "yunet-2023mar-sface-2021dec-mediapipe-face-v1"
FACE_VERSION = 2
EXPRESSION_SEQUENCE = ["smile", "mouth_open"]
EXPRESSION_COLUMNS = [1, 2, 3, 4, 5, 9, 10, 19, 20, 25, 44, 45]
IDENTITY_THRESHOLD = 0.45
FRAME_IDENTITY_THRESHOLD = 0.363
EXPRESSION_THRESHOLD = 0.12


def compatible(template):
    return (template.get("version") == FACE_VERSION and template.get("layer") == "face"
            and template.get("model") == FACE_MODEL
            and template.get("expression_sequence") == EXPRESSION_SEQUENCE)


def expression_pose(blendshapes):
    """Classify one frame for both the live prompt and the recorded sequence."""
    smile = (blendshapes[44] + blendshapes[45]) / 2
    mouth = blendshapes[25]
    if mouth >= 0.4:
        return "mouth open"
    if smile >= 0.4 and mouth < 0.35:
        return "smile"
    if smile < 0.25 and mouth < 0.25:
        return "relaxed"
    return None


def prepare_face(capture):
    if capture.get("model") != FACE_MODEL:
        raise ValueError("Face model changed; record your face again")
    times_ms = np.asarray(capture["times"], dtype=float)
    x = matrix(capture["values"], minimum=20)
    if (times_ms.ndim != 1 or len(times_ms) != len(x) or not np.isfinite(times_ms).all()
            or np.any(np.diff(times_ms) <= 0)):
        raise ValueError("Invalid capture timing")
    # Keep phone timestamps in milliseconds so exact hold and gap limits stay inclusive.
    times_ms = times_ms - times_ms[0]
    duration = float(times_ms[-1] / 1000)
    if not 5.0 <= duration <= 8.0:
        raise ValueError("Keep your face visible for the whole 6.5-second recording")
    if np.max(np.diff(times_ms)) > 800:
        raise ValueError("Tracking lost for too long; please retry")
    if x.shape[1] != 52 or np.any((x < 0) | (x > 1)):
        raise ValueError("Invalid facial expressions")
    embeddings = matrix(capture["identity"], minimum=20)
    if embeddings.shape != (len(times_ms), 128):
        raise ValueError("Invalid face identity samples")
    norms = np.linalg.norm(embeddings, axis=1, keepdims=True)
    if np.any(norms < 1e-8):
        raise ValueError("Face identity is not clear; move closer")
    embeddings = embeddings / norms
    center = embeddings.mean(axis=0)
    norm = np.linalg.norm(center)
    if norm < 1e-8:
        raise ValueError("Keep the same person in frame throughout the recording")
    center /= norm
    if np.min(embeddings @ center) < IDENTITY_THRESHOLD:
        raise ValueError("Keep the same person in frame throughout the recording")
    # Explicit ordered expression checks prevent an almost-neutral sequence from
    # passing a distance averaged across quiet blendshape channels.
    labels = [expression_pose(frame) for frame in x]
    stable = []
    start = 0
    for end in range(1, len(labels) + 1):
        if end == len(labels) or labels[end] != labels[start]:
            if labels[start] is not None and times_ms[end - 1] - times_ms[start] >= 200:
                if not stable or stable[-1] != labels[start]:
                    stable.append(labels[start])
            start = end
    if stable != ["relaxed", "smile", "relaxed", "mouth open", "relaxed"]:
        raise ValueError("Follow the expressions: relax, smile, relax, open mouth, relax")
    signal = resample(smooth(resample(x[:, EXPRESSION_COLUMNS], 96, times_ms)))
    return {"signal": signal.tolist(), "identity": center.tolist(),
            "identity_frames": embeddings.tolist(), "duration": duration}


def enroll_face(captures):
    if len(captures) != 1:
        raise ValueError("Record one complete face and expression sequence")
    sample = prepare_face(captures[0])
    frames = np.asarray(sample["identity_frames"])
    if np.min(frames @ frames.T) < IDENTITY_THRESHOLD:
        raise ValueError("Keep the same person in frame throughout enrollment")
    sample.pop("identity_frames")
    return {"version": FACE_VERSION, "layer": "face", "model": FACE_MODEL,
            "expression_sequence": EXPRESSION_SEQUENCE.copy(), "samples": [sample],
            "identity_threshold": IDENTITY_THRESHOLD, "frame_identity_threshold": FRAME_IDENTITY_THRESHOLD,
            "threshold": EXPRESSION_THRESHOLD, "mu": 0.0, "sigma": 0.0}


def score_face(capture, template, minimum_score=0.8):
    if not compatible(template):
        raise ValueError("Face model changed; record your face and expressions again")
    candidate = prepare_face(capture)
    reference = template["samples"][0]
    similarity = float(np.clip(np.dot(candidate["identity"], reference["identity"]), -1, 1))
    frame_similarity = float(np.min(np.asarray(candidate["identity_frames"]) @ reference["identity"]))
    expression_distance = dtw(candidate["signal"], reference["signal"])
    # Ratios <= 1 independently; no compensating weighted fusion.
    identity_ratio = (1 - similarity) / (1 - template["identity_threshold"])
    frame_ratio = (1 - frame_similarity) / (1 - template["frame_identity_threshold"])
    expression_ratio = expression_distance / template["threshold"]
    ratio = max(identity_ratio, frame_ratio, expression_ratio)
    value = float(np.clip(1 - 0.2 * ratio, 0, 1))
    identity_passed = identity_ratio <= 1 and frame_ratio <= 1
    expression_passed = expression_ratio <= 1
    return {"score": value, "confidence": min(1.0, len(capture["times"]) / 60),
            "passed": bool(identity_passed and expression_passed and value >= minimum_score),
            "details": {"identity_passed": bool(identity_passed), "expression_passed": bool(expression_passed),
                        "identity_similarity": similarity, "minimum_frame_similarity": frame_similarity,
                        "identity_threshold": template["identity_threshold"],
                        "frame_identity_threshold": template["frame_identity_threshold"],
                        "distance": expression_distance, "threshold": template["threshold"], "ratio": ratio}}
