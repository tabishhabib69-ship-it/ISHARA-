"""Train a word-level (dynamic sign) model from hand-landmark sequences.

  python psl_words_prep.py                     # -> data/psl_words.pkl
  python words_train.py --data data/psl_words.pkl --name pslw
  python gislr_prep.py                         # -> data/asl_words.pkl
  python words_train.py --data data/asl_words.pkl --name aslw

Writes output/signora_<name>.tflite + labels and installs them into the app.
The pickle holds seqs [frames, 21*n_hands, 2], signs, groups, n_hands. With
enough groups (signers) the test set holds out whole signers.
"""
import argparse
import pickle
import shutil
from multiprocessing import Pool
from pathlib import Path

import numpy as np

import words_features as wf

# TensorFlow is imported inside main(): pool workers re-import this module on
# Windows (spawn), and loading TF in every worker exhausts memory.
tf = None

HERE = Path(__file__).resolve().parent
OUT = HERE / "output"
APP_ASSETS = HERE.parent / "android" / "app" / "src" / "main" / "assets"

_SEQS, _NH = None, 2


def _init(seqs, nh):
    global _SEQS, _NH
    _SEQS, _NH = seqs, nh


def _feat(args):
    i, seed = args
    s = _SEQS[i].astype(np.float32)
    if seed is not None:
        s = wf.augment(s, np.random.default_rng(seed), _NH)
    return wf.sequence_features(s, _NH)


def featurise(pool, idx, seed=None):
    jobs = [(int(i), None if seed is None else seed * 1_000_003 + int(i)) for i in idx]
    return np.stack(pool.map(_feat, jobs, chunksize=128))


def build_model(x_sample, n_classes, fdim):
    norm = tf.keras.layers.Normalization(axis=-1)
    norm.adapt(x_sample.reshape(-1, fdim))
    inp = tf.keras.Input(shape=(wf.SEQ_LEN, fdim))
    x = norm(inp)
    x = tf.keras.layers.Dense(192)(x)
    x = tf.keras.layers.BatchNormalization()(x)
    x = tf.keras.layers.ReLU()(x)
    for k in (5, 5, 3):
        h = tf.keras.layers.Conv1D(192, k, padding="same")(x)
        h = tf.keras.layers.BatchNormalization()(h)
        h = tf.keras.layers.ReLU()(h)
        h = tf.keras.layers.Dropout(0.25)(h)
        x = tf.keras.layers.Add()([x, h])
    x = tf.keras.layers.Concatenate()([tf.keras.layers.GlobalAveragePooling1D()(x),
                                       tf.keras.layers.GlobalMaxPooling1D()(x)])
    x = tf.keras.layers.Dropout(0.4)(x)
    x = tf.keras.layers.Dense(256, activation="relu")(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    out = tf.keras.layers.Dense(n_classes, activation="softmax")(x)
    return tf.keras.Model(inp, out)


def split(groups, y, rng):
    g = np.array(sorted(set(groups)))
    if len(g) >= 10:
        rng.shuffle(g)
        te_g, va_g = set(g[:3]), set(g[3:5])
        te = np.where(np.isin(groups, list(te_g)))[0]
        va = np.where(np.isin(groups, list(va_g)))[0]
        tr = np.where(~np.isin(groups, list(te_g | va_g)))[0]
        return tr, va, te, "by signer"
    from sklearn.model_selection import train_test_split
    idx = np.arange(len(y))
    tr, te = train_test_split(idx, test_size=0.15, stratify=y, random_state=0)
    tr, va = train_test_split(tr, test_size=0.12, stratify=y[tr], random_state=0)
    return tr, va, te, "random"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--name", required=True, help="model name: signora_<name>.tflite")
    ap.add_argument("--epochs", type=int, default=60)
    ap.add_argument("--no-install", action="store_true")
    a = ap.parse_args()
    global tf
    import tensorflow as tf
    from sklearn.metrics import classification_report
    from train import export_tflite, tflite_accuracy

    d = pickle.load(open(a.data, "rb"))
    seqs, signs, groups, nh = d["seqs"], np.array(d["signs"]), np.array(d["groups"]), d["n_hands"]
    labels = sorted(set(signs))
    y = np.array([labels.index(s) for s in signs])
    fdim = wf.feat_dim(nh)
    tr, va, te, how = split(groups, y, np.random.default_rng(0))
    print(f"{len(seqs)} sequences, {len(labels)} words, {nh} hand(s), {fdim} features/frame")
    print(f"train {len(tr)} | val {len(va)} | test {len(te)}  (split {how})", flush=True)

    with Pool(processes=6, initializer=_init, initargs=(seqs, nh)) as pool:
        x_va, x_te = featurise(pool, va), featurise(pool, te)
        x0 = featurise(pool, tr, seed=0)
        model = build_model(x0, len(labels), fdim)
        model.compile(optimizer=tf.keras.optimizers.Adam(1e-3),
                      loss=tf.keras.losses.SparseCategoricalCrossentropy(),
                      metrics=["accuracy"])
        best, best_w, wait, lr = -1.0, None, 0, 1e-3
        for ep in range(a.epochs):
            x_tr = x0 if ep == 0 else featurise(pool, tr, seed=ep)
            h = model.fit(x_tr, y[tr], validation_data=(x_va, y[va]), epochs=1,
                          batch_size=128, verbose=0)
            va_acc = h.history["val_accuracy"][-1]
            print(f"epoch {ep + 1:3d}  loss {h.history['loss'][-1]:.3f}  "
                  f"acc {h.history['accuracy'][-1]:.3f}  val {va_acc:.3f}  lr {lr:.1e}", flush=True)
            if va_acc > best:
                best, best_w, wait = va_acc, model.get_weights(), 0
            else:
                wait += 1
                if wait % 5 == 0:
                    lr *= 0.5
                    model.optimizer.learning_rate.assign(lr)
                if wait >= 14:
                    break
        model.set_weights(best_w)

    prob = model.predict(x_te, verbose=0)
    pred = prob.argmax(1)
    print(classification_report(y[te], pred, labels=list(range(len(labels))),
                                target_names=labels, digits=3, zero_division=0))
    top3 = (np.argsort(-prob, 1)[:, :3] == y[te][:, None]).any(1).mean()
    print(f"test top-1 {np.mean(pred == y[te]):.3f}  top-3 {top3:.3f}")

    OUT.mkdir(exist_ok=True)
    tfl, lbl = OUT / f"signora_{a.name}.tflite", OUT / f"signora_{a.name}_labels.txt"
    export_tflite(model, tfl)
    lbl.write_text("\n".join(labels) + "\n", encoding="utf-8")
    print(f"TFLite test accuracy: {tflite_accuracy(tfl, x_te, y[te]):.4f} "
          f"({tfl.stat().st_size // 1024} KB)")
    if not a.no_install:
        shutil.copy2(tfl, APP_ASSETS / tfl.name)
        shutil.copy2(lbl, APP_ASSETS / lbl.name)
        print("Installed into", APP_ASSETS)


if __name__ == "__main__":
    main()
