"""
Step 1: run MediaPipe on every dataset image and save the 21 hand landmarks.

Uses the same hand_landmarker.task file and the same settings as the app
(android/.../MainActivity.kt), so training data looks like what the phone sees.

Usage:
  python extract_landmarks.py --data "D:/datasets/asl_alphabet_train" --per-class 1500

--data must point at the folder that contains one sub-folder per class
(A, B, ..., Z, del, nothing, space). Output: output/asl_landmarks.npz
"""
import argparse
import os
import sys
import time
from pathlib import Path

import numpy as np
import mediapipe as mp
from mediapipe.tasks import python as mp_python
from mediapipe.tasks.python import vision

from labels import LABELS, PSL_URDU

HERE = Path(__file__).resolve().parent
TASK_FILE = HERE.parent / "android" / "app" / "src" / "main" / "assets" / "hand_landmarker.task"
IMG_EXT = {".jpg", ".jpeg", ".png", ".bmp"}


def make_detector():
    if not TASK_FILE.exists():
        sys.exit(f"hand_landmarker.task not found at {TASK_FILE}")
    opts = vision.HandLandmarkerOptions(
        base_options=mp_python.BaseOptions(model_asset_path=str(TASK_FILE)),
        running_mode=vision.RunningMode.IMAGE,
        num_hands=1,
        min_hand_detection_confidence=0.3,
        min_hand_presence_confidence=0.3,
        min_tracking_confidence=0.3,
    )
    return vision.HandLandmarker.create_from_options(opts)


def landmarks_for(detector, path: Path):
    # Decode in Python: mp.Image.create_from_file can't open non-ASCII paths.
    import cv2
    bgr = cv2.imdecode(np.fromfile(str(path), dtype=np.uint8), cv2.IMREAD_COLOR)
    if bgr is None:
        raise ValueError("unreadable image")
    image = mp.Image(image_format=mp.ImageFormat.SRGB,
                     data=np.ascontiguousarray(cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)))
    res = detector.detect(image)
    if not res.hand_landmarks:
        return None
    # Same aspect-ratio correction as the app: map into a square space by
    # dividing both axes by the longer side (z follows x).
    w, h = image.width, image.height
    long_side = max(w, h)
    sx, sy = w / long_side, h / long_side
    return np.array([[p.x * sx, p.y * sy, p.z * sx] for p in res.hand_landmarks[0]],
                    dtype=np.float32)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, help="folder with one sub-folder per class")
    ap.add_argument("--per-class", type=int, default=1500,
                    help="max images per class (0 = all)")
    ap.add_argument("--lang", choices=sorted(LABELS), default="asl")
    ap.add_argument("--out", default=None, help="default: output/<lang>_landmarks.npz")
    args = ap.parse_args()
    labels = LABELS[args.lang]
    if args.out is None:
        args.out = str(HERE / "output" / f"{args.lang}_landmarks.npz")

    root = Path(args.data)
    folders = {d.name.lower(): d for d in root.iterdir() if d.is_dir()}
    if args.lang == "psl":
        # Some PSL datasets name folders by the Urdu letter ("Ain ع") instead
        # of our class name: match those by the letter they contain.
        by_char = {ch: name.lower() for name, ch in PSL_URDU.items()}
        for d in root.iterdir():
            if not d.is_dir() or d.name.lower() in {l.lower() for l in labels}:
                continue
            name = d.name
            try:  # zip tools often extract UTF-8 names as cp437 mojibake ("╪╣" = "ع")
                name = name.encode("cp437").decode("utf-8")
            except (UnicodeEncodeError, UnicodeDecodeError):
                pass
            chars = [c for c in name if c in by_char]
            if len(chars) == 1:
                folders.setdefault(by_char[chars[0]], d)
    missing = [l for l in labels if l.lower() not in folders]
    if len(missing) == len(labels):
        sys.exit(f"No class folders found in {root}. Point --data at the folder "
                 f"that contains A, B, C ... sub-folders.")
    if missing:
        print(f"Note: no folder for {missing} — those classes get no samples.")

    detector = make_detector()
    rng = np.random.default_rng(0)
    all_lm, all_y = [], []
    t0 = time.time()

    for idx, label in enumerate(labels):
        folder = folders.get(label.lower())
        if folder is None:
            continue
        files = sorted(p for p in folder.iterdir() if p.suffix.lower() in IMG_EXT)
        if args.per_class and len(files) > args.per_class:
            files = [files[i] for i in rng.choice(len(files), args.per_class, replace=False)]
        found = 0
        for f in files:
            try:
                lm = landmarks_for(detector, f)
            except Exception as e:  # unreadable image
                print(f"  skip {f.name}: {e}")
                continue
            if lm is not None:
                all_lm.append(lm)
                all_y.append(idx)
                found += 1
        print(f"[{idx + 1:2d}/{len(labels)}] {label:8s} hand found in "
              f"{found}/{len(files)} images  ({time.time() - t0:.0f}s)", flush=True)

    os.makedirs(Path(args.out).parent, exist_ok=True)
    np.savez_compressed(args.out, landmarks=np.stack(all_lm), labels=np.array(all_y))
    print(f"Saved {len(all_y)} samples -> {args.out}")


if __name__ == "__main__":
    main()
