import numpy as np


def capture(layer, variant=0, count=60):
    duration = {"face": 6.4, "body": 4, "hand": 3}[layer]
    t = np.linspace(0, duration, count)
    phase = t / duration * 2 * np.pi
    if layer == "hand":
        values = np.column_stack([0.5 + 0.16 * np.cos(phase), 0.5 + 0.12 * np.sin(phase), np.zeros(count)])
        values[:, :2] += variant * 0.001
    elif layer == "body":
        values = np.column_stack([0.5 + 0.18 * np.sin(phase + i * 0.2 + variant * 0.01) for i in range(12)])
    else:
        values = np.zeros((count,52))
        values[(t >= 1.5) & (t < 3),44:46] = .72 + min(variant*.001,.1)
        values[(t >= 4) & (t < 5.5),25] = .7 + min(variant*.001,.1)
    result = {"times": (t * 1000).tolist(), "values": values.tolist()}
    if layer == "face":
        from vault_core.face import FACE_MODEL
        identity = np.zeros((count,128)); identity[:,0] = 1
        identity[:,1] = variant*.001
        result["identity"] = identity.tolist()
        result["model"] = FACE_MODEL
    return result
