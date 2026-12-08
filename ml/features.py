"""
Feature extraction — Python twin of lib/services/landmark_processor.dart.

The app computes these 99 numbers on the phone and feeds them straight into
the TFLite model (no scaler in between), so this file MUST stay identical to
the Dart code. tests/landmark_parity_test.dart checks that they agree.

Layout (99):
  63  normalised x,y,z of the 21 landmarks (wrist at origin, / palm size)
  15  joint angles (radians)
  18  distances between landmark pairs
   3  palm orientation (roll, pitch, yaw)
"""
import numpy as np

WRIST = 0
PALM_REF = 9  # middle-finger MCP

JOINT_TRIPLETS = np.array([
    [1, 2, 3], [2, 3, 4],
    [5, 6, 7], [6, 7, 8],
    [9, 10, 11], [10, 11, 12],
    [13, 14, 15], [14, 15, 16],
    [17, 18, 19], [18, 19, 20],
    [0, 5, 9], [0, 9, 13], [0, 13, 17],
    [5, 9, 13], [9, 13, 17],
])

DISTANCE_PAIRS = np.array([
    [4, 8], [4, 12], [4, 16], [4, 20],
    [8, 0], [12, 0], [16, 0], [20, 0],
    [8, 12], [12, 16], [16, 20],
    [5, 9], [9, 13], [13, 17],
    [5, 8], [9, 12], [13, 16], [17, 20],
])


def normalise(lm: np.ndarray) -> np.ndarray:
    """lm: (N, 21, 3) raw landmarks -> (N, 21, 3) wrist-origin, palm-scaled.

    Rows whose palm size is ~0 come back as NaN (the app returns null there).
    """
    t = lm - lm[:, WRIST:WRIST + 1, :]
    palm = np.linalg.norm(t[:, PALM_REF, :], axis=1)
    out = t / palm[:, None, None]
    out[palm < 1e-6] = np.nan
    return out


def _angles(n: np.ndarray) -> np.ndarray:
    a = n[:, JOINT_TRIPLETS[:, 0]]
    b = n[:, JOINT_TRIPLETS[:, 1]]
    c = n[:, JOINT_TRIPLETS[:, 2]]
    ba, bc = a - b, c - b
    nba = np.linalg.norm(ba, axis=2)
    nbc = np.linalg.norm(bc, axis=2)
    dot = (ba * bc).sum(axis=2)
    with np.errstate(divide="ignore", invalid="ignore"):
        cos = np.clip(dot / (nba * nbc), -1.0, 1.0)
    ang = np.arccos(cos)
    ang[(nba < 1e-8) | (nbc < 1e-8)] = 0.0
    return ang


def _distances(n: np.ndarray) -> np.ndarray:
    return np.linalg.norm(n[:, DISTANCE_PAIRS[:, 0]] - n[:, DISTANCE_PAIRS[:, 1]], axis=2)


def _orientation(n: np.ndarray) -> np.ndarray:
    i = n[:, 5] - n[:, 0]
    p = n[:, 17] - n[:, 0]
    nrm = np.cross(i, p)
    length = np.linalg.norm(nrm, axis=1)
    with np.errstate(divide="ignore", invalid="ignore"):
        nrm = nrm / length[:, None]
    nx, ny, nz = nrm[:, 0], nrm[:, 1], nrm[:, 2]
    out = np.stack([np.arctan2(ny, nz), np.arctan2(nx, nz), np.arctan2(nx, ny)], axis=1)
    out[length < 1e-8] = 0.0
    return out


def extract(lm: np.ndarray) -> np.ndarray:
    """lm: (N, 21, 3) or (21, 3) raw landmarks -> (N, 99) float32 features."""
    lm = np.asarray(lm, dtype=np.float64)
    if lm.ndim == 2:
        lm = lm[None]
    n = normalise(lm)
    feats = np.concatenate(
        [n.reshape(len(n), 63), _angles(n), _distances(n), _orientation(n)], axis=1
    )
    return feats.astype(np.float32)
