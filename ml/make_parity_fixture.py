"""Writes test/fixtures/feature_parity.json: random hands + Python features.

test/landmark_parity_test.dart recomputes the features in Dart and checks
they match, so training (Python) and the app (Dart) can't silently drift.
"""
import json
from pathlib import Path

import numpy as np

import features

rng = np.random.default_rng(42)
hands = rng.uniform(0.1, 0.9, size=(20, 21, 3))
hands[:, :, 2] = rng.normal(0, 0.05, size=(20, 21))
feats = features.extract(hands).astype(np.float64)

out = Path(__file__).resolve().parent.parent / "test" / "fixtures" / "feature_parity.json"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(json.dumps({"landmarks": hands.tolist(), "features": feats.tolist()}))
print(f"wrote {out}")
