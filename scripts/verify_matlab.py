"""Run real MATLAB face tests and compare both gates with Python.

No camera or personal biometric data is used. A report is written only after
all native MATLAB tests and cross-language cases pass.
"""
import argparse
import copy
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT), str(ROOT / 'matlab-engine')]
from matlab_host import open_engine, prepare_engine, select_backend
from vault_core.face import FACE_MODEL, enroll_face, score_face


def synthetic_capture():
    t = np.linspace(0, 6.5, 80)
    values = np.full((80, 52), 0.02)
    values[(t >= 1.5) & (t < 3), 44:46] = 0.75
    values[(t >= 4) & (t < 5.5), 25] = 0.75
    identity = np.zeros((80, 128))
    identity[:, 0] = 1
    return {'times': (t * 1000).tolist(), 'values': values.tolist(),
            'identity': identity.tolist(), 'model': FACE_MODEL}


def parity_cases():
    baseline = synthetic_capture()
    cases = {'authentic': baseline}
    similar = copy.deepcopy(baseline)
    similar['values'] = (np.asarray(similar['values']) + 0.01).tolist()
    cases['authentic_variation'] = similar
    wrong_person = copy.deepcopy(baseline)
    wrong_person['identity'] = np.roll(np.asarray(baseline['identity']), 1, axis=1).tolist()
    cases['wrong_person_same_expressions'] = wrong_person
    wrong_expressions = copy.deepcopy(baseline)
    values = np.asarray(wrong_expressions['values'])
    values[:, 1:6] = 0.95
    wrong_expressions['values'] = values.tolist()
    cases['same_person_different_expressions'] = wrong_expressions
    partial_match = copy.deepcopy(baseline)
    angles = np.full(80, 0.5)
    angles[40] = 1.3
    identities = np.zeros((80, 128))
    identities[:, 0], identities[:, 1] = np.cos(angles), np.sin(angles)
    partial_match['identity'] = identities.tolist()
    cases['one_identity_frame_mismatches'] = partial_match
    return cases


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--matlab-root')
    parser.add_argument('--output', default='.local/matlab-face-validation.json')
    args = parser.parse_args()
    _, installation = select_backend('matlab-engine', args.matlab_root)
    if os.getenv('VAULT_ENGINE_PREPARED') != str(installation.root):
        env = prepare_engine(installation, ROOT)
        env['VAULT_ENGINE_PREPARED'] = str(installation.root)
        return subprocess.call([sys.executable, __file__, *sys.argv[1:]], env=env, cwd=ROOT)
    engine, details = open_engine()
    report = {'engine': 'matlab-engine', **details, 'model': FACE_MODEL,
              'input': 'synthetic test signals; not a biometric accuracy or webcam study', 'cases': {}}
    try:
        tests = str(ROOT / 'matlab-engine/tests').replace("'", "''")
        result = engine.eval(f"vaultTests=runtests('{tests}'); "
            "jsonencode(struct('passed',sum([vaultTests.Passed]),'total',numel(vaultTests)))", nargout=1)
        report['matlab_unit_tests'] = json.loads(result)
        unit = report['matlab_unit_tests']
        if not unit['total'] or unit['passed'] != unit['total']:
            raise AssertionError('MATLAB unit tests did not all pass')
        captures = [synthetic_capture()]
        template = json.loads(engine.vaulte_engine(json.dumps(
            {'operation': 'enroll', 'layer': 'face', 'captures': captures}), nargout=1))['template']
        reference = enroll_face(captures)
        for key in ('version', 'layer', 'model', 'expression_sequence', 'identity_threshold',
                    'frame_identity_threshold', 'threshold', 'mu', 'sigma'):
            assert template[key] == reference[key], key
        for key in ('signal', 'identity'):
            np.testing.assert_allclose(template['samples'][0][key], reference['samples'][0][key], rtol=0, atol=1e-8)
        for name, sample in parity_cases().items():
            before = time.perf_counter()
            actual = json.loads(engine.vaulte_engine(json.dumps({'operation': 'score', 'layer': 'face',
                'capture': sample, 'template': template, 'minimum_score': 0.8}), nargout=1))
            elapsed = (time.perf_counter() - before) * 1000
            expected = score_face(sample, reference)
            errors = [abs(actual['score'] - expected['score'])]
            for key in ('identity_similarity', 'minimum_frame_similarity', 'distance', 'threshold', 'ratio'):
                errors.append(abs(actual['details'][key] - expected['details'][key]))
            assert actual['passed'] == expected['passed'], name
            for key in ('identity_passed', 'expression_passed'):
                assert actual['details'][key] == expected['details'][key], (name, key)
            maximum = max(errors)
            assert maximum < 1e-8, (name, maximum)
            report['cases'][name] = {'passed': actual['passed'], 'maximum_absolute_difference': maximum,
                                     'decision_ms': elapsed}
    finally:
        engine.quit()
    path = ROOT / args.output
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
