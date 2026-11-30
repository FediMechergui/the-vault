"""Per-session face identity and expression trackers; no body/hand runtime."""
from collections import OrderedDict
from pathlib import Path
import threading
import time
from vault_core.face_runtime import FacePipeline
from vault_core.face_models import verified


class Tracker:
    def __init__(self, layer, models):
        if layer != "face":
            raise ValueError("Only face identity and expressions are supported")
        self.pipeline = FacePipeline(models)
        self.lock = threading.Lock()
        self.touched = time.monotonic()

    def extract(self, jpeg, timestamp):
        with self.lock:
            self.touched = time.monotonic()
            return self.pipeline.extract(jpeg, timestamp)

    def close(self):
        with self.lock:
            self.pipeline.close()


class TrackerPool:
    def __init__(self, models, capacity=5):
        self.models = Path(models)
        self.capacity = capacity
        self.items = OrderedDict()
        self.lock = threading.Lock()

    def extract(self, sid, layer, jpeg, timestamp):
        key = (sid, layer)
        with self.lock:
            now = time.monotonic()
            for old in [k for k, v in self.items.items() if now - v.touched > 60]:
                self.items.pop(old).close()
            if key not in self.items:
                if len(self.items) >= self.capacity:
                    self.items.popitem(last=False)[1].close()
                self.items[key] = Tracker(layer, self.models)
            tracker = self.items[key]
            self.items.move_to_end(key)
            # Retain pool lock until extraction completes; protects close/eviction.
            return tracker.extract(jpeg, timestamp)

    def release(self, sid):
        with self.lock:
            for key in [key for key in self.items if key[0] == sid]:
                self.items.pop(key).close()

    def ready(self):
        return verified(self.models)
