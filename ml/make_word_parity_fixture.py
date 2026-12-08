"""Write test/fixtures/word_feature_parity.json: random clips + the features
ml/words_features.py computes for them. test/word_parity_test.dart checks the
Dart twin (lib/services/word_features.dart) gives the same numbers."""
import json
from pathlib import Path

import numpy as np

import words_features as wf

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "test" / "fixtures" / "word_feature_parity.json"


def main():
    rng = np.random.default_rng(7)
    cases = []
    for k in range(12):
        n_hands = 2 if k % 2 == 0 else 1
        n = int(rng.integers(3, 70))
        seq = rng.uniform(0.1, 0.9, (n, 42, 2)).astype(np.float32)
        if n_hands == 2:
            for h in range(2):                       # hands missing in some frames
                miss = rng.random(n) < (0.2 if h == 0 else 0.6)
                seq[miss, h * 21:(h + 1) * 21] = np.nan
            seq[:2] = np.nan                         # leading empty frames
        else:
            seq[:, 21:] = np.nan                     # ASL data: main hand only
        feats = wf.sequence_features(seq[:, :21 * n_hands] if n_hands == 1 else seq, n_hands)
        clip = [[None if np.isnan(f[h * 21, 0]) else f[h * 21:(h + 1) * 21].tolist()
                 for h in range(2)] for f in seq]
        cases.append({"n_hands": n_hands, "clip": clip, "features": feats.reshape(-1).tolist()})
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps({"cases": cases}))
    print("wrote", OUT, len(cases), "cases")


if __name__ == "__main__":
    main()
