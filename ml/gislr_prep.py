"""ASL word data from Kaggle markwijkhuizen/gislr-dataset-public (preprocessed
Google ISLR) -> data/asl_words.pkl for words_train.py.

X.npy is [94477, 64, 66, 3]; rows follow the competition's train.csv order
(verified: y.npy == train.csv signs). Points 0..39 lips, 40..60 the dominant
hand (mirrored when right-handed), 61..65 that arm. Only frames with the
dominant hand are kept, packed at the start; the rest are zero.
We keep only the hand (the phone runs only the hand landmarker).
"""
import argparse
import os
import pickle
from pathlib import Path

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
WORDS = ('hello bye thankyou please yes no fine wait now later water drink food milk hungry '
         'thirsty home mom dad brother girl boy man person happy sad sick sleepy mad go look '
         'sleep talk listen read give find finish where who why police morning night tomorrow '
         'bad like see hear hot car').split()
HAND = slice(40, 61)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default=str(HERE / "data"))
    ap.add_argument("--out", default=str(HERE / "data" / "asl_words.pkl"))
    a = ap.parse_args()
    X = np.load(os.path.join(a.data, "gislr", "X.npy"), mmap_mode="r", allow_pickle=False)
    df = pd.read_csv(os.path.join(a.data, "islr", "train.csv"))
    rows = np.where(df.sign.isin(WORDS))[0]
    seqs, signs, groups = [], [], []
    for r in rows:
        hand = np.array(X[r, :, HAND, :2], dtype=np.float32)      # [64, 21, 2]
        keep = np.abs(hand).sum((1, 2)) > 0
        if keep.sum() < 2:
            continue
        seqs.append(hand[keep].astype(np.float16))
        signs.append(df.sign[r]); groups.append(int(df.participant_id[r]))
    with open(a.out, "wb") as f:
        pickle.dump({"seqs": seqs, "signs": signs, "groups": groups, "n_hands": 1}, f)
    print(f"saved {len(seqs)} sequences, {len(set(signs))} words, "
          f"{len(set(groups))} signers -> {a.out}")


if __name__ == "__main__":
    main()
