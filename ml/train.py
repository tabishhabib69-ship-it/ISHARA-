"""
Step 2: train a sign model (--lang asl | num) and export it for the app.

Usage:
  python train.py                 # reads output/asl_landmarks.npz
  python train.py --no-install    # don't copy the result into the app

Writes output/signora_asl.tflite + output/signora_asl_labels.txt and (unless
--no-install) copies both into android/app/src/main/assets/.
"""
import argparse
import shutil
from pathlib import Path

import numpy as np
import tensorflow as tf
from sklearn.metrics import classification_report
from sklearn.model_selection import train_test_split

import features
from labels import LABELS, label_lines

HERE = Path(__file__).resolve().parent
OUT = HERE / "output"
APP_ASSETS = HERE.parent / "android" / "app" / "src" / "main" / "assets"


# ── Augmentation on raw landmarks (then features are recomputed) ─────────────
def _rot(axis, deg):
    t = np.deg2rad(deg)
    c, s = np.cos(t), np.sin(t)
    if axis == "z":
        return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])  # y


def augment(lm: np.ndarray, rng, copies: int) -> np.ndarray:
    out = []
    for _ in range(copies):
        a = lm.copy()
        centre = a[:, :1, :]
        a = a - centre
        for i in range(len(a)):
            r = _rot("z", rng.uniform(-15, 15)) @ _rot("y", rng.uniform(-15, 15))
            a[i] = a[i] @ r.T
        a *= rng.uniform(0.9, 1.1, size=(len(a), 1, 1))           # size jitter
        a += rng.normal(0, 0.004, size=a.shape)                     # landmark noise
        flip = rng.random(len(a)) < 0.5                             # left hand
        a[flip, :, 0] *= -1
        out.append(a + centre)
    return np.concatenate(out)


def mirrored(lm: np.ndarray) -> np.ndarray:
    m = lm.copy()
    m[:, :, 0] = -m[:, :, 0]
    return m


def clean(x, y):
    ok = np.isfinite(x).all(axis=1)
    return x[ok], y[ok]


# ── Model: small residual MLP ─────────────────────────────────────────────────
def build_model(train_x, n_classes):
    norm = tf.keras.layers.Normalization()
    norm.adapt(train_x)  # baked into the model; the app sends raw features
    inp = tf.keras.Input(shape=(99,))
    x = norm(inp)
    x = tf.keras.layers.Dense(256, activation="relu")(x)
    for _ in range(2):
        h = tf.keras.layers.Dense(256)(x)
        h = tf.keras.layers.BatchNormalization()(h)
        h = tf.keras.layers.ReLU()(h)
        h = tf.keras.layers.Dropout(0.3)(h)
        h = tf.keras.layers.Dense(256)(h)
        h = tf.keras.layers.BatchNormalization()(h)
        x = tf.keras.layers.ReLU()(tf.keras.layers.Add()([x, h]))
    x = tf.keras.layers.Dropout(0.3)(x)
    out = tf.keras.layers.Dense(n_classes, activation="softmax")(x)
    return tf.keras.Model(inp, out)


def export_tflite(model, path: Path):
    # Go through a SavedModel: converting a tf.function directly drops the
    # Keras 3 weights (the result looked fine but predicted garbage).
    saved = OUT / "saved_model"
    if saved.exists():
        shutil.rmtree(saved)
    model.export(str(saved), format="tf_saved_model")
    conv = tf.lite.TFLiteConverter.from_saved_model(str(saved))
    path.write_bytes(conv.convert())


def tflite_accuracy(path: Path, x, y):
    interp = tf.lite.Interpreter(model_path=str(path))
    interp.allocate_tensors()
    i_in = interp.get_input_details()[0]["index"]
    i_out = interp.get_output_details()[0]["index"]
    hits = 0
    for xi, yi in zip(x, y):
        interp.set_tensor(i_in, xi[None].astype(np.float32))
        interp.invoke()
        hits += int(np.argmax(interp.get_tensor(i_out)[0]) == yi)
    return hits / len(y)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", choices=sorted(LABELS), default="asl")
    ap.add_argument("--data", default=None, help="default: output/<lang>_landmarks.npz")
    ap.add_argument("--epochs", type=int, default=60)
    ap.add_argument("--no-install", action="store_true")
    args = ap.parse_args()
    labels = LABELS[args.lang]
    d = np.load(args.data or str(OUT / f"{args.lang}_landmarks.npz"))
    lm, y = d["landmarks"].astype(np.float64), d["labels"]
    n_classes = len(labels)
    # "nothing" images have no hand, so any landmarks found there are false
    # detections. The app shows nothing when no hand is found anyway.
    if "nothing" in labels:
        keep = y != labels.index("nothing")
        lm, y = lm[keep], y[keep]
    print(f"{len(y)} samples, {len(np.unique(y))} classes with data")

    lm_tr, lm_te, y_tr, y_te = train_test_split(lm, y, test_size=0.15, stratify=y, random_state=0)
    lm_tr, lm_va, y_tr, y_va = train_test_split(lm_tr, y_tr, test_size=0.15, stratify=y_tr, random_state=0)

    rng = np.random.default_rng(0)
    lm_aug = np.concatenate([lm_tr, mirrored(lm_tr), augment(lm_tr, rng, copies=3)])
    y_aug = np.concatenate([y_tr, y_tr] + [y_tr] * 3)
    x_tr, y_tr2 = clean(features.extract(lm_aug), y_aug)
    x_va, y_va = clean(features.extract(lm_va), y_va)
    x_te, y_te = clean(features.extract(lm_te), y_te)
    print(f"train {len(x_tr)} (with augmentation) | val {len(x_va)} | test {len(x_te)}")

    model = build_model(x_tr, n_classes)
    model.compile(optimizer=tf.keras.optimizers.Adam(1e-3),
                  loss="sparse_categorical_crossentropy", metrics=["accuracy"])
    model.fit(
        x_tr, y_tr2, validation_data=(x_va, y_va), epochs=args.epochs, batch_size=256,
        verbose=2,
        callbacks=[
            tf.keras.callbacks.EarlyStopping(monitor="val_accuracy", patience=10,
                                             restore_best_weights=True),
            tf.keras.callbacks.ReduceLROnPlateau(monitor="val_loss", factor=0.5, patience=4),
        ],
    )

    pred = model.predict(x_te, verbose=0).argmax(axis=1)
    present = sorted(np.unique(y_te))
    print(classification_report(y_te, pred, labels=present,
                                target_names=[labels[i] for i in present], digits=3))

    OUT.mkdir(exist_ok=True)
    tfl = OUT / f"signora_{args.lang}.tflite"
    lbl = OUT / f"signora_{args.lang}_labels.txt"
    export_tflite(model, tfl)
    lbl.write_text("\n".join(label_lines(args.lang)) + "\n", encoding="utf-8")
    acc = tflite_accuracy(tfl, x_te, y_te)
    print(f"TFLite test accuracy: {acc:.4f}  ({tfl.stat().st_size // 1024} KB)")

    if not args.no_install:
        APP_ASSETS.mkdir(parents=True, exist_ok=True)
        shutil.copy2(tfl, APP_ASSETS / tfl.name)
        shutil.copy2(lbl, APP_ASSETS / lbl.name)
        print(f"Installed into {APP_ASSETS}")


if __name__ == "__main__":
    main()
