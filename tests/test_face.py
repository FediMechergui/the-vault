import copy
import numpy as np
import pytest
from vault_core.face import enroll_face, score_face, prepare_face, FACE_MODEL
from .samples import capture


def test_one_recording_requires_person_and_expressions_independently():
    reference = capture('face')
    template = enroll_face([reference])
    assert score_face(capture('face', .5), template)['passed']
    other = copy.deepcopy(reference)
    other['identity'] = np.tile(np.eye(128)[1], (60, 1)).tolist()
    result = score_face(other, template)
    assert not result['passed'] and not result['details']['identity_passed']
    assert result['details']['expression_passed']
    expression = copy.deepcopy(reference)
    x = np.asarray(expression['values'])
    x[:, 1:6] = .9  # Same required sequence but a different recorded expression pattern.
    expression['values'] = x.tolist()
    result = score_face(expression, template)
    assert not result['passed'] and result['details']['identity_passed']
    assert not result['details']['expression_passed']


def test_swapped_or_missing_expressions_cannot_unlock():
    reference = capture('face')
    reversed_capture = copy.deepcopy(reference)
    reversed_capture['values'] = reversed_capture['values'][::-1]
    with pytest.raises(ValueError, match='Follow the expressions'):
        prepare_face(reversed_capture)
    reference['values'] = np.zeros((60, 52)).tolist()
    with pytest.raises(ValueError, match='Follow the expressions'):
        prepare_face(reference)


def test_mixed_people_cannot_be_enrolled_as_one_identity():
    reference = capture('face')
    reference['identity'][30:] = np.tile(np.eye(128)[1], (30,1)).tolist()
    with pytest.raises(ValueError, match='same person'):
        enroll_face([reference])


def test_a_different_person_for_one_frame_does_not_get_averaged_away():
    reference = capture('face')
    template = enroll_face([reference])
    other = np.zeros(128); other[0] = .4; other[1] = np.sqrt(1-.4**2)
    reference['identity'][30] = other.tolist()
    with pytest.raises(ValueError, match='same person'):
        score_face(reference, template)


@pytest.mark.parametrize('field,value', [('model','old-model'), ('identity',[[0]*128]*60),
    ('values', [[float('nan')]*52]*60), ('times',[0]*60)])
def test_invalid_input_fails_closed(field,value):
    reference = capture('face'); reference[field] = value
    with pytest.raises(ValueError):
        prepare_face(reference)


def test_old_face_geometry_template_cannot_unlock():
    with pytest.raises(ValueError, match='again'):
        score_face(capture('face'), {'version':1, 'layer':'face'})


def test_timing_tolerates_a_short_drop_but_rejects_a_tracking_gap():
    reference = capture('face')
    for key in ['times','values','identity']:
        reference[key] = reference[key][::2]
    assert prepare_face(reference)['duration'] == reference['times'][-1] / 1000
    reference['times'][15:] = [t+1000 for t in reference['times'][15:]]
    with pytest.raises(ValueError, match='Tracking'):
        prepare_face(reference)


def test_phone_timestamps_keep_exact_hold_and_tracking_gap_limits():
    # At this epoch, converting timestamps to seconds first rounds the 200 ms
    # smile down and the 800 ms gap up.
    epoch_ms = 1_796_820_000_000
    offsets = np.r_[0, 100, 900:6500:100]
    reference = capture('face', count=len(offsets))
    reference['times'] = (epoch_ms + offsets).tolist()
    values = np.zeros((len(offsets), 52))
    values[(offsets >= 1400) & (offsets <= 1600), 44:46] = .75
    values[(offsets >= 4000) & (offsets <= 5500), 25] = .75
    reference['values'] = values.tolist()
    assert prepare_face(reference)['duration'] == 6.4

    short_hold = copy.deepcopy(reference)
    short_hold['times'][reference['times'].index(epoch_ms + 1600)] -= 1
    with pytest.raises(ValueError, match='Follow the expressions'):
        prepare_face(short_hold)

    reference['times'][1] -= 1
    with pytest.raises(ValueError, match='Tracking lost'):
        prepare_face(reference)


def test_model_manifest_checks_content_not_just_filenames(tmp_path):
    from vault_core.face_models import MODELS, verified
    for name in MODELS:
        (tmp_path/name).write_bytes(b'wrong model')
    assert not verified(tmp_path)
