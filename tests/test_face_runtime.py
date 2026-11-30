import io
import numpy as np
import pytest
from PIL import Image
from vault_core.face_runtime import FacePipeline, same_face_region
from vault_core.face_models import verified


def test_two_detectors_must_agree_on_which_face():
    points = [[.2,.2,0], [.4,.5,0]]
    assert same_face_region(points, [110,80,160,180], 640,480)
    assert not same_face_region(points, [400,80,160,180], 640,480)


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
