"""Smoke-test real inference on official public MediaPipe test assets.

Downloads only the upstream test fixtures; never opens the user's webcam.
Raw fixture images stay in memory. The report contains counts/timing only.
"""
from pathlib import Path
from urllib.request import urlopen
import argparse
import json
import os
import sys
import time
import cv2
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / 'vision-py'))
os.environ.setdefault('MPLCONFIGDIR', str(ROOT / '.local' / 'matplotlib'))
from src.detector import TrackerPool


def main(output=ROOT / 'docs' / 'vision-smoke.json'):
    pool = TrackerPool(ROOT / 'vision-py/models')
    report = {}
    for layer, name, expected in [('face', 'portrait.jpg', 468)]:
        with urlopen('https://storage.googleapis.com/mediapipe-assets/' + name, timeout=30) as response:
            raw = response.read()
        decoded = cv2.imdecode(np.frombuffer(raw, np.uint8), cv2.IMREAD_COLOR)
        h, w = decoded.shape[:2]
        ratio = min(1, 640 / max(w, h))
        decoded = cv2.resize(decoded, (int(w * ratio), int(h * ratio)))
        jpeg = cv2.imencode('.jpg', decoded, [cv2.IMWRITE_JPEG_QUALITY, 70])[1].tobytes()
        times = []
        for i in range(16):
            started = time.perf_counter()
            result = pool.extract('official-fixture-' + layer, layer, jpeg, (i + 1) * 67)
            times.append((time.perf_counter() - started) * 1000)
        assert len(result['landmarks']) == expected, (layer, result.get('message'))
        assert len(result['features']) == 52
        assert result['quality'], result['message']
        assert len(result['identity']) == 128
        assert abs(np.linalg.norm(result['identity']) - 1) < 1e-8
        # Keep the lit face from the public fixture and darken its surroundings.
        height, width = decoded.shape[:2]
        xy = np.asarray(result['landmarks'])[:, :2] * [width, height]
        margin = np.ptp(xy, axis=0) / 4
        left, top = np.maximum(0, np.floor(xy.min(axis=0) - margin)).astype(int)
        right, bottom = np.minimum([width, height], np.ceil(xy.max(axis=0) + margin)).astype(int)
        dark = np.zeros_like(decoded)
        dark[top:bottom, left:right] = decoded[top:bottom, left:right]
        assert dark.mean() < 22, 'Fixture must exercise the original whole-frame lighting cutoff'
        dark_jpeg = cv2.imencode('.jpg', dark, [cv2.IMWRITE_JPEG_QUALITY, 70])[1].tobytes()
        dark_result = pool.extract('dark-background', layer, dark_jpeg, 67)
        assert dark_result['quality'] and len(dark_result['landmarks']) == expected, dark_result.get('message')
        pool.release('dark-background')
        report[layer] = {'fixture': name, 'landmark_count': len(result['landmarks']),
                         'dark_background_landmark_count': len(dark_result['landmarks']),
                         'feature_count': len(result['features']), 'quality': result['quality'],
                         'gesture': result.get('gesture'), 'warm_inference_p50_ms': float(np.median(times[1:])),
                         'warm_inference_p95_ms': float(np.percentile(times[1:], 95)),
                         'measurement': 'Local CPU inference on a repeated public still image; not mobile end-to-end FPS.'}
        pool.release('official-fixture-' + layer)
    output.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=ROOT / 'docs' / 'vision-smoke.json')
    main(parser.parse_args().output)
