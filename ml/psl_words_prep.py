"""PSL word dataset (Kaggle mohib123456/dynamic-word-level-pakistan-sign-language-dataset)
-> data/psl_words.pkl for words_train.py.

Layout: <source>_data/<word>/<seq>/<frame>.npy, each frame 126 floats =
left hand 21x(x,y,z) then right hand 21x(x,y,z) in image coords, zeros = no hand.
"""
import argparse
import os
import pickle
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE / "data" / "psl" / "words" / "PakistanSignLanguageDatasetV2" / "PakistanSignLanguageDatasetV2"
SKIP = {"test_word"}


def load_seq(folder):
    frames = sorted((f for f in os.listdir(folder) if f.endswith(".npy")), key=lambda f: int(f[:-4]))
    a = np.stack([np.load(os.path.join(folder, f), allow_pickle=False) for f in frames]).astype(np.float32)
    hands = a.reshape(len(a), 2, 21, 3)[..., :2]           # drop z
    empty = np.abs(hands).sum(axis=(2, 3)) == 0             # [frames, 2]
    hands[empty] = np.nan
    return hands.reshape(len(a), 42, 2).astype(np.float16)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=str(ROOT))
    ap.add_argument("--out", default=str(HERE / "data" / "psl_words.pkl"))
    a = ap.parse_args()
    jobs = []                                   # (folder, word, source)
    for src in sorted(os.listdir(a.root)):
        sp = os.path.join(a.root, src)
        if not os.path.isdir(sp):
            continue
        for word in sorted(os.listdir(sp)):
            wp = os.path.join(sp, word)
            if word in SKIP or not os.path.isdir(wp):
                continue
            jobs += [(os.path.join(wp, s), word, src) for s in os.listdir(wp)]
    print(len(jobs), "sequences to read", flush=True)
    seqs, signs, groups = [], [], []
    # ~400k tiny files: reading is disk-latency bound, so read many at once.
    with ThreadPoolExecutor(32) as ex:
        for k, (seq, (_, word, src)) in enumerate(zip(ex.map(lambda j: load_seq(j[0]), jobs), jobs)):
            if (k + 1) % 1000 == 0:
                print(k + 1, flush=True)
            if np.isnan(seq[:, ::21, 0]).all():                     # no hand at all
                continue
            seqs.append(seq); signs.append(word); groups.append(src)  # signers unknown -> random split
    with open(a.out, "wb") as f:
        pickle.dump({"seqs": seqs, "signs": signs, "groups": groups, "n_hands": 2}, f)
    print(f"saved {len(seqs)} sequences, {len(set(signs))} words -> {a.out}")


if __name__ == "__main__":
    main()
