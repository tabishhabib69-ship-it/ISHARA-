"""Word-level (dynamic sign) features from hand landmarks only.

The phone runs only MediaPipe HandLandmarker, so training uses only hands too.
The Dart twin lives in lib/services/word_features.dart and must stay identical.

Input sequence: [frames, 21 * n_hands, 2], x/y in normalised image coords,
NaN = hand not detected. Slot 0 = first hand, slot 1 = second hand.

Pipeline (same on phone):
  1. canonicalise: the hand seen in more frames goes to slot 0
  2. trim frames before the first / after the last frame with any hand
  3. pick SEQ_LEN frames evenly spread over what is left
  4. per frame and hand: 21 image points centred on the image middle (42),
     21 points relative to the wrist and scaled by hand size (42), presence (1)
"""
import numpy as np

SEQ_LEN = 24
PER_HAND = 42 + 42 + 1


def feat_dim(n_hands):
    return PER_HAND * n_hands


def _present(seq, h):
    return ~np.isnan(seq[:, h * 21, 0])


def canonicalise(seq, n_hands):
    if n_hands == 2 and _present(seq, 1).sum() > _present(seq, 0).sum():
        seq = np.concatenate([seq[:, 21:42], seq[:, 0:21]], axis=1)
    return seq


def trim(seq, n_hands):
    any_hand = np.zeros(len(seq), bool)
    for h in range(n_hands):
        any_hand |= _present(seq, h)
    v = np.where(any_hand)[0]
    if len(v) == 0:
        return seq
    return seq[v[0]:v[-1] + 1]


def resample_idx(n, t=SEQ_LEN):
    return np.round(np.linspace(0, n - 1, t)).astype(np.int64)


def frame_features(f, n_hands):
    out = np.zeros(feat_dim(n_hands), np.float32)
    for h in range(n_hands):
        hand = f[h * 21:(h + 1) * 21]
        if np.isnan(hand[0, 0]):
            continue
        o = h * PER_HAND
        out[o:o + 42] = (hand - 0.5).reshape(-1)
        loc = hand - hand[0]
        size = np.linalg.norm(loc[9])
        if size > 1e-4:
            loc = loc / size
        out[o + 42:o + 84] = loc.reshape(-1)
        out[o + 84] = 1.0
    return out


def sequence_features(seq, n_hands, t=SEQ_LEN):
    seq = np.asarray(seq, np.float32)
    seq = trim(canonicalise(seq, n_hands), n_hands)
    idx = resample_idx(len(seq), t)
    return np.stack([frame_features(seq[i], n_hands) for i in idx])


def augment(seq, rng, n_hands):
    seq = np.asarray(seq, np.float32).copy()
    seq = canonicalise(seq, n_hands)
    if rng.random() < 0.5:                      # left-handed signer / mirrored camera
        seq[..., 0] = 1.0 - seq[..., 0]
    ang = rng.normal(0, 0.12)                   # camera tilt
    sx, sy = rng.uniform(0.8, 1.2, 2)           # distance + unknown aspect ratio
    R = np.array([[np.cos(ang), -np.sin(ang)], [np.sin(ang), np.cos(ang)]]) * [sx, sy]
    seq = (seq - 0.5) @ R.T + 0.5 + rng.normal(0, 0.05, 2)
    seq = trim(seq, n_hands)
    n = len(seq)
    if n > 6:                                   # loose start / end
        a = rng.integers(0, n // 8 + 1)
        b = n - rng.integers(0, n // 8 + 1)
        seq = seq[a:max(b, a + 4)]
        n = len(seq)
    if n > 4 and rng.random() < 0.6:            # low phone frame rate
        k = rng.integers(min(4, n), n + 1)
        seq = seq[np.sort(rng.choice(n, size=k, replace=False))]
    if rng.random() < 0.3:                      # detector misses
        m = rng.random(len(seq)) < 0.15
        h = rng.integers(0, n_hands)
        seq[m, h * 21:(h + 1) * 21] = np.nan
    return seq + rng.normal(0, 0.004, seq.shape)
