"""ASL word data WITH the mouth, for face-aware word features (words_features2).

Like gislr_prep.py, but keeps all 250 signs (or --words) and, per frame, the
40 lip points next to the dominant hand:

  seqs[i]  [frames, 21, 2]  dominant hand (frames without the hand dropped)
  lips[i]  [frames, 40, 2]  lips on the same frames (all zero = no face)

In X.npy the hand is mirrored for right-handed signers but the lips are not,
which puts the dominant hand right of the mouth in 99.6% of clips; the phone
copies that convention (see words_features2.canonicalise).
"""
import argparse
import os
import pickle
from pathlib import Path

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
LIPS, HAND = slice(0, 40), slice(40, 61)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default=str(HERE / "data"))
    ap.add_argument("--out", default=str(HERE / "data" / "asl_words2.pkl"))
    ap.add_argument("--words", default="", help="comma list; default all 250")
    a = ap.parse_args()
    X = np.load(os.path.join(a.data, "gislr", "X.npy"), mmap_mode="r", allow_pickle=False)
    df = pd.read_csv(os.path.join(a.data, "islr", "train.csv"))
    words = [w for w in a.words.split(",") if w] or sorted(df.sign.unique())
    rows = np.where(df.sign.isin(words))[0]
    seqs, lips, signs, groups = [], [], [], []
    for n, r in enumerate(rows):
        f = np.array(X[r, :, :61, :2], dtype=np.float32)        # [64, 61, 2]
        hand, lip = f[:, HAND], f[:, LIPS]
        keep = np.abs(hand).sum((1, 2)) > 0
        if keep.sum() < 2:
            continue
        seqs.append(hand[keep].astype(np.float16))
        lips.append(lip[keep].astype(np.float16))
        signs.append(df.sign[r]); groups.append(int(df.participant_id[r]))
        if n % 10000 == 0:
            print(f"{n}/{len(rows)}", flush=True)
    with open(a.out, "wb") as fh:
        pickle.dump({"seqs": seqs, "lips": lips, "signs": signs, "groups": groups,
                     "n_hands": 1}, fh, protocol=4)
    print(f"saved {len(seqs)} sequences, {len(set(signs))} words, "
          f"{len(set(groups))} signers -> {a.out}")


if __name__ == "__main__":
    main()
