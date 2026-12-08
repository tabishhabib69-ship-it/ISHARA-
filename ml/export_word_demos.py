"""Export one demo clip per word for the app's Learn screen.

For each word the "most typical" recording is chosen (the one whose features are
closest to the word's average) and its hand points are saved, already trimmed and
resampled to 24 frames, to assets/word_signs/<name>.json. The app animates them
as a hand skeleton, so users see the sign exactly as the model learned it.
ASL clips also carry the signer's lips (from the GISLR data) as a face reference.
"""
import json
import os
import pickle
from pathlib import Path

import numpy as np
import pandas as pd

import words_features as wf

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent / "assets" / "word_signs"


def medoid(seqs, n_hands):
    feats = np.stack([wf.sequence_features(s.astype(np.float32), n_hands).reshape(-1) for s in seqs])
    mu = feats.mean(0)
    return int(np.argmin(np.linalg.norm(feats - mu, axis=1)))


def clip_points(seq, n_hands):
    """Same canonicalise/trim/resample as training; returns frames x hands x 21 x 2 (None = missing)."""
    seq = wf.trim(wf.canonicalise(seq.astype(np.float32), n_hands), n_hands)
    idx = wf.resample_idx(len(seq))
    out = []
    for i in idx:
        frame = []
        for h in range(n_hands):
            pts = seq[i, h * 21:(h + 1) * 21]
            frame.append(None if np.isnan(pts[0, 0]) else np.round(pts, 4).tolist())
        out.append(frame)
    return out, idx


def export(pkl, name, lips_for=None, max_per_word=60):
    d = pickle.load(open(HERE / "data" / pkl, "rb"))
    seqs, signs, nh = d["seqs"], np.array(d["signs"]), d["n_hands"]
    demos = {}
    for w in sorted(set(signs)):
        idx = np.where(signs == w)[0][:max_per_word]
        best = idx[medoid([seqs[i] for i in idx], nh)]
        frames, fidx = clip_points(seqs[best], nh)
        entry = {"frames": frames}
        if lips_for is not None:
            lips = lips_for(best)
            if lips is not None:
                entry["lips"] = np.round(lips[np.clip(fidx, 0, len(lips) - 1)], 4).tolist()
        demos[w] = entry
    ASSETS.mkdir(parents=True, exist_ok=True)
    path = ASSETS / f"{name}.json"
    path.write_text(json.dumps({"hands": nh, "words": demos}, separators=(",", ":")))
    print(f"{name}: {len(demos)} words -> {path} ({path.stat().st_size // 1024} KB)")


def gislr_lips():
    """Lips of each asl_words.pkl sequence (same row order as gislr_prep.py)."""
    X = np.load(HERE / "data" / "gislr" / "X.npy", mmap_mode="r", allow_pickle=False)
    df = pd.read_csv(HERE / "data" / "islr" / "train.csv")
    from gislr_prep import WORDS
    rows = [r for r in np.where(df.sign.isin(WORDS))[0]
            if (np.abs(X[r, :, 40:61, :2]).sum((1, 2)) > 0).sum() >= 2]

    def get(i):
        r = rows[i]
        keep = np.abs(np.array(X[r, :, 40:61, :2])).sum((1, 2)) > 0
        return np.array(X[r, :, 0:40, :2])[keep]        # lips in the kept frames
    return get


if __name__ == "__main__":
    export("asl_words.pkl", "aslw", lips_for=gislr_lips())
    export("psl_words.pkl", "pslw")
