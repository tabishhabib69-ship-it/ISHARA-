"""
Record training data for the "gestures" model from a webcam.

Usage (from the ml/ folder):
  .venv\\Scripts\\python record_gestures.py              # all gestures
  .venv\\Scripts\\python record_gestures.py --only phone  # redo one gesture

For each gesture the window shows what to do, counts down, then records for a
few seconds while you hold the sign (move the hand a little, turn it slightly,
move closer / further). Each round alternates right and left hand. Press q to
quit (what is recorded so far is kept).

Output: output/gest_landmarks.npz  (same format as extract_landmarks.py, so
`python train.py --lang gest` can train it). Landmarks are extracted exactly like
extract_landmarks.py / the app: same hand_landmarker.task, same aspect fix.
"""
import argparse
import sys
import time
from pathlib import Path

import cv2
import mediapipe as mp
import numpy as np
from mediapipe.tasks import python as mp_python
from mediapipe.tasks.python import vision

from labels import GEST_LABELS

HERE = Path(__file__).resolve().parent
TASK_FILE = HERE.parent / "android" / "app" / "src" / "main" / "assets" / "hand_landmarker.task"
OUT = HERE / "output" / "gest_landmarks.npz"

HELP = {
    "phone": "PHONE: thumb + little finger out, other fingers curled (call-me hand)",
    "victory": "VICTORY: index + middle finger up in a V, others curled",
    "thumbs_up": "THUMBS UP: fist with the thumb pointing up",
    "i_love_you": "I LOVE YOU: thumb, index and little finger out, middle + ring down",
    "other": "OTHER: any NON-gesture hand - open palm, fist, pointing, OK sign, relaxed hand, change often",
}
ROUNDS = {"other": 4}          # more variety needed for the 'other' class
SECONDS = 9                    # recording time per round
COUNTDOWN = 4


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


def landmarks(detector, bgr):
    image = mp.Image(image_format=mp.ImageFormat.SRGB,
                     data=np.ascontiguousarray(cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)))
    res = detector.detect(image)
    if not res.hand_landmarks:
        return None
    w, h = image.width, image.height
    long_side = max(w, h)
    sx, sy = w / long_side, h / long_side            # same aspect fix as the app
    return np.array([[p.x * sx, p.y * sy, p.z * sx] for p in res.hand_landmarks[0]],
                    dtype=np.float32)


def put(frame, text, y, color=(255, 255, 255), scale=0.7):
    cv2.putText(frame, text, (16, y), cv2.FONT_HERSHEY_SIMPLEX, scale, (0, 0, 0), 4, cv2.LINE_AA)
    cv2.putText(frame, text, (16, y), cv2.FONT_HERSHEY_SIMPLEX, scale, color, 2, cv2.LINE_AA)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", choices=GEST_LABELS, help="record just this gesture")
    ap.add_argument("--camera", type=int, default=0)
    args = ap.parse_args()

    cap = cv2.VideoCapture(args.camera, cv2.CAP_DSHOW)
    if not cap.isOpened():
        sys.exit("Could not open the webcam.")
    detector = make_detector()

    # Keep earlier recordings of gestures we are not redoing.
    data = {}
    if OUT.exists():
        old = np.load(OUT)
        for i, name in enumerate(GEST_LABELS):
            m = old["labels"] == i
            if m.any():
                data[name] = list(old["landmarks"][m])
    todo = [args.only] if args.only else list(GEST_LABELS)
    for name in todo:
        data[name] = []

    win = "Record gestures (q = quit)"
    quit_all = False
    # Wait until the person is ready.
    while True:
        ok, frame = cap.read()
        if not ok:
            continue
        view = cv2.flip(frame, 1)
        put(view, "Sit in front of the camera, hand visible.", 40)
        put(view, "Press SPACE to start  (q = quit)", 80, (0, 255, 255), 0.9)
        cv2.imshow(win, view)
        k = cv2.waitKey(1) & 0xFF
        if k == ord(" "):
            break
        if k == ord("q"):
            quit_all = True
            break
    for name in todo:
        if quit_all:
            break
        for rnd in range(ROUNDS.get(name, 2)):
            hand = "RIGHT" if rnd % 2 == 0 else "LEFT"
            if name == "other":
                hand = "either"
            # countdown
            t0 = time.time()
            while time.time() - t0 < COUNTDOWN and not quit_all:
                ok, frame = cap.read()
                if not ok:
                    continue
                view = cv2.flip(frame, 1)
                left = COUNTDOWN - int(time.time() - t0)
                put(view, HELP[name], 30, (0, 255, 255), 0.55)
                put(view, f"Round {rnd + 1}/{ROUNDS.get(name, 2)} - use your {hand} hand", 62)
                put(view, f"Get ready... {left}", 110, (0, 200, 255), 1.1)
                cv2.imshow(win, view)
                if cv2.waitKey(1) & 0xFF == ord("q"):
                    quit_all = True
            if quit_all:
                break
            # record
            t0 = time.time()
            got = 0
            while time.time() - t0 < SECONDS:
                ok, frame = cap.read()
                if not ok:
                    continue
                lm = landmarks(detector, frame)
                if lm is not None:
                    data[name].append(lm)
                    got += 1
                view = cv2.flip(frame, 1)
                put(view, HELP[name], 30, (0, 255, 255), 0.55)
                put(view, f"RECORDING ({hand} hand) - hold it, move a little", 62, (0, 255, 0))
                put(view, f"samples: {got}   {int(SECONDS - (time.time() - t0))}s", 100,
                    (0, 255, 0) if lm is not None else (0, 0, 255))
                cv2.imshow(win, view)
                if cv2.waitKey(1) & 0xFF == ord("q"):
                    quit_all = True
                    break
            print(f"{name} round {rnd + 1}: {got} samples", flush=True)
            if quit_all:
                break
        if quit_all:
            break

    cap.release()
    cv2.destroyAllWindows()

    lms, ys = [], []
    for i, name in enumerate(GEST_LABELS):
        for lm in data.get(name, []):
            lms.append(lm)
            ys.append(i)
    if not lms:
        sys.exit("Nothing recorded.")
    OUT.parent.mkdir(exist_ok=True)
    np.savez_compressed(OUT, landmarks=np.stack(lms), labels=np.array(ys))
    counts = {n: len(data.get(n, [])) for n in GEST_LABELS}
    print("Saved", len(ys), "samples ->", OUT, counts)


if __name__ == "__main__":
    main()
