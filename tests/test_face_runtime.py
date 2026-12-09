import io
from types import SimpleNamespace
from unittest.mock import Mock

import numpy as np
import pytest
from PIL import Image
from vault_core.face_runtime import FacePipeline, same_face_region
from vault_core.face_models import verified
from vault_core.signals import LandmarkFilter


def test_two_detectors_must_agree_on_which_face():
    points = [[.2,.2,0], [.4,.5,0]]
    assert same_face_region(points, [110,80,160,180], 640,480)
    assert not same_face_region(points, [400,80,160,180], 640,480)


@pytest.fixture
def frame_pipeline():
    # Supply model outputs while exercising the real JPEG/quality/feedback path.
    pipeline = FacePipeline.__new__(FacePipeline)
    pipeline.last_timestamp = -1
    pipeline.filter = LandmarkFilter()
    pipeline.detector = Mock()
    pipeline.detector.detect.return_value = (1, np.array([[200, 140, 120, 140]]))
    pipeline.recognizer = Mock()
    pipeline.recognizer.feature.return_value = np.ones(128)
    pipeline.landmarker = Mock()
    points = [SimpleNamespace(x=(200 + t * 120) / 640, y=(140 + t * 140) / 480, z=0)
              for t in np.linspace(0, 1, 468)]
    blends = [SimpleNamespace(index=i, score=0.0) for i in range(52)]
    pipeline.landmarker.detect_for_video.return_value = SimpleNamespace(
        face_landmarks=[points], face_blendshapes=[blends])
    return pipeline, blends


def frame_jpeg(background, face):
    pixels = np.full((480, 640, 3), background, dtype=np.uint8)
    pixels[140:280, 200:320] = face
    jpeg = io.BytesIO()
    Image.fromarray(pixels).save(jpeg, format="JPEG")
    return jpeg.getvalue()


def test_lighting_uses_the_detected_face(frame_pipeline):
    pipeline, _ = frame_pipeline
    bright_face = pipeline.extract(frame_jpeg(background=0, face=155), 100)
    assert bright_face["quality"] and len(bright_face["landmarks"]) == 468
    dark_face = pipeline.extract(frame_jpeg(background=0, face=10), 200)
    assert not dark_face["quality"] and dark_face["message"] == "Find a brighter spot"
    backlit = pipeline.extract(frame_jpeg(background=155, face=10), 250)
    assert backlit["quality"]  # A previously usable frame still reaches the models.
    pipeline.detector.detect.return_value = (1, None)
    dark_room = pipeline.extract(frame_jpeg(background=0, face=0), 300)
    assert not dark_room["quality"] and dark_room["message"] == "Find a brighter spot"


@pytest.mark.parametrize("box,action", [
    ([-3, 50, 150, 200], "step back"),
    ([100, 100, 50, 60], "Move closer"),
])
def test_framing_feedback_gives_the_correct_direction(frame_pipeline, box, action):
    pipeline, _ = frame_pipeline
    pipeline.detector.detect.return_value = (1, np.array([box]))
    result = pipeline.extract(frame_jpeg(background=155, face=155), 100)
    assert not result["quality"] and action in result["message"]


@pytest.mark.parametrize("smile,mouth,blink,expected", [
    (0.3, 0.1, 0.0, "between poses"), (0.6, 0.35, 0.0, "between poses"),
    (0.6, 0.34, 0.0, "smile"), (0.6, 0.4, 0.0, "mouth open"),
    (0.1, 0.1, 0.0, "relaxed"), (0.1, 0.1, 0.8, "blink"),
])
def test_live_gesture_reports_only_recognized_poses(frame_pipeline, smile, mouth, blink, expected):
    pipeline, blends = frame_pipeline
    blends[44].score = blends[45].score = smile
    blends[25].score = mouth
    blends[9].score = blends[10].score = blink
    feedback = pipeline.extract(frame_jpeg(background=155, face=155), 100)
    assert feedback["quality"] and feedback["gesture"] == expected
    assert feedback["blink"] == blink


@pytest.mark.skipif(not verified(), reason='Download pinned models to run real inference smoke')
def test_real_models_reject_blank_and_oversized_frames_without_identity():
    pipeline = FacePipeline()
    try:
        jpeg = io.BytesIO()
        Image.new('RGB',(640,480),(120,120,120)).save(jpeg, format='JPEG')
        result = pipeline.extract(jpeg.getvalue(),1000)
        assert result['quality'] is False and 'identity' not in result
        with pytest.raises(ValueError, match='Timestamp'):
            pipeline.extract(jpeg.getvalue(),1000)
        large = io.BytesIO()
        Image.new('RGB',(1400,480)).save(large, format='JPEG')
        with pytest.raises(ValueError, match='1280'):
            pipeline.extract(large.getvalue(),2000)
    finally:
        pipeline.close()
