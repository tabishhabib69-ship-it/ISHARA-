"""Add PSL dictionary words (psl.org.pk) to the Learn screen.

For each wanted word: find its page in the dictionary, download the sign video,
run MediaPipe HandLandmarker (same .task file as the app) on every frame, then
trim + resample to 24 frames exactly like export_word_demos.py and merge the
result into assets/word_signs/pslw.json. Also records the video URL in
assets/word_signs/psl_videos.json and writes the English/Urdu names to
ml/output/psl_new_labels.json for lib/services/word_labels.dart.

Usage: python add_psl_words.py --work <scratch dir>
"""
import argparse, json, re, sys
from pathlib import Path

import cv2
import mediapipe as mp
import numpy as np
import requests
from mediapipe.tasks import python as mp_python
from mediapipe.tasks.python import vision

import words_features as wf

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent / "assets" / "word_signs"
TASK = HERE.parent / "android" / "app" / "src" / "main" / "assets" / "hand_landmarker.task"
BASE = "https://psl.org.pk"

# app key -> (dictionary slug, English name shown in the app)
WANT = {
    "sorry": ("sorry", "Sorry"), "welcome": ("welcome", "Welcome"),
    "how_are_you": ("how-are-you", "How are you?"),
    "i_am_fine": ("i-am-fine-thank-you", "I am fine, thank you"),
    "good_night": ("good-night", "Good night"),
    "good_afternoon": ("good-afternoon", "Good afternoon"),
    "good_evening": ("good-evening", "Good evening"),
    "what_is_your_name": ("what-is-your-name", "What is your name?"),
    "nice_to_meet_you": ("nice-to-meet-you", "Nice to meet you"),
    "okay": ("ok", "Okay"), "understand": ("understand", "Understand"),
    "again": ("again", "Again"), "know": ("know", "Know"),
    "what": ("what", "What?"), "when": ("when", "When?"), "how": ("how", "How?"),
    "how_much": ("how-much", "How much?"), "which": ("which", "Which?"),
    "eat": ("eat", "Eat"), "tea": ("tea", "Tea"), "bread": ("bread", "Bread"),
    "roti": ("roti", "Roti"), "rice": ("rice", "Rice"), "fruit": ("fruit", "Fruit"),
    "father": ("father", "Father"), "sister": ("sister", "Sister"),
    "son": ("son", "Son"), "daughter": ("daughter", "Daughter"),
    "husband": ("husband", "Husband"), "wife": ("wife", "Wife"),
    "best_friend": ("best-friend", "Best friend"),
    "friend_female": ("friend-female", "Friend (female)"),
    "teacher": ("teacher", "Teacher"), "love": ("love", "Love"),
    "dont_be_afraid": ("don-t-be-afraid", "Don't be afraid"),
    "tired": ("tired", "Tired"), "excited": ("excited", "Excited"),
    "proud": ("proud", "Proud"), "worried": ("worried", "Worried"),
    "hurt": ("hurt", "Hurt / Pain"), "sick": ("sick", "Sick"),
    "medicine": ("medicine", "Medicine"), "hospital": ("hospital", "Hospital"),
    "fever": ("fever", "Fever"), "emergency": ("emergency", "Emergency"),
    "fire": ("fire", "Fire"), "dangerous": ("dangerous", "Dangerous"),
    "ambulance": ("ambulance", "Ambulance"),
    "call_the_ambulance": ("call-the-ambulance", "Call the ambulance"),
    "today": ("today", "Today"), "yesterday": ("yesterday", "Yesterday"),
    "tomorrow": ("tomorrow", "Tomorrow"),
    "week": ("week", "Week"), "month": ("month", "Month"), "year": ("year", "Year"),
    "here": ("here", "Here"), "there": ("there", "There"),
    "school": ("school", "School"), "work": ("work", "Work"),
    "market": ("market", "Market"), "mosque": ("mosque", "Mosque"),
    "sit": ("sit", "Sit"), "stand": ("stand", "Stand"), "walk": ("walk", "Walk"),
    "run": ("run", "Run"), "buy": ("buy", "Buy"), "sell": ("sell", "Sell"),
    "learn": ("learn", "Learn"), "write": ("write", "Write"),
    "think": ("think", "Think"), "remember": ("remember", "Remember"),
    "forget": ("forget", "Forget"), "play": ("play-game", "Play"),
    "wait": ("wait", "Wait"), "name": ("name", "Name"),
}

H = {"User-Agent": "Mozilla/5.0"}


def find_page(catalog, slug):
    for v in catalog.values():
        for href, _id, s in v["links"]:
            if s == slug:
                return BASE + href
    return None


def page_info(url):
    t = requests.get(url, headers=H, timeout=60).text.replace('\\"', '"')
    mp4 = re.findall(r'https://[a-z0-9.]*cloudfront[^"\s\\]+\.mp4', t)
    ur = re.findall(r'"title_secondary":"([^"]*)"', t)
    return (mp4[0] if mp4 else None), (ur[0] if ur else None)


def make_detector():
    opts = vision.HandLandmarkerOptions(
        base_options=mp_python.BaseOptions(model_asset_path=str(TASK)),
        running_mode=vision.RunningMode.VIDEO, num_hands=2,
        min_hand_detection_confidence=0.4, min_hand_presence_confidence=0.4,
        min_tracking_confidence=0.4)
    return vision.HandLandmarker.create_from_options(opts)


def extract(path):
    """-> seq [frames, 42, 2] (x/w, y/h; NaN = no hand), video w, h, fps, frames"""
    det = make_detector()
    cap = cv2.VideoCapture(str(path))
    fps = cap.get(cv2.CAP_PROP_FPS) or 30
    seq, best = [], None
    i = 0
    while True:
        ok, bgr = cap.read()
        if not ok:
            break
        h, w = bgr.shape[:2]
        small = cv2.resize(bgr, (960, int(960 * h / w)))
        # The dictionary videos show an illustration (often with people and
        # hands) on the right: hide it so only the signer is detected.
        small[:, int(0.58 * small.shape[1]):] = 128
        img = mp.Image(image_format=mp.ImageFormat.SRGB,
                       data=np.ascontiguousarray(cv2.cvtColor(small, cv2.COLOR_BGR2RGB)))
        res = det.detect_for_video(img, int(i * 1000 / fps))
        fr = np.full((42, 2), np.nan, np.float32)
        for lm, hd in zip(res.hand_landmarks, res.handedness):
            slot = 0 if hd[0].category_name == "Left" else 1
            if not np.isnan(fr[slot * 21, 0]):
                slot = 1 - slot
            pts = np.array([[p.x, p.y] for p in lm], np.float32)
            # hands hanging at the bottom edge = resting, not signing
            if pts[:, 1].mean() > 0.88:
                continue
            fr[slot * 21:(slot + 1) * 21] = pts
        seq.append(fr)
        nh = int((~np.isnan(fr[:, 0])).sum())
        if nh > 0 and (not best or nh > best[0]):
            best = (nh, i, bgr.copy(), fr.copy())
        i += 1
    cap.release()
    det.close()
    return np.stack(seq), w, h, fps, best


def first_segment(seq, gap=15, min_present=8):
    """Frames of the first signing burst (hands present, gaps < `gap` frames)."""
    pres = ~np.isnan(seq[:, 0, 0]) | ~np.isnan(seq[:, 21, 0])
    idx = np.where(pres)[0]
    if len(idx) == 0:
        return seq, 0, len(seq) - 1
    segs, a, prev = [], idx[0], idx[0]
    for i in idx[1:]:
        if i - prev > gap:
            segs.append((a, prev)); a = i
        prev = i
    segs.append((a, prev))
    for a, b in segs:
        if pres[a:b + 1].sum() >= min_present:
            return seq[a:b + 1], a, b
    return seq, idx[0], idx[-1]


def to_clip(seq, w, h):
    s = wf.trim(wf.canonicalise(seq, 2), 2)
    idx = wf.resample_idx(len(s))
    # The app rescales PSL y by 9/16 (clips assumed 16:9): keep shapes right
    # for any video size by pre-compensating.
    k = (h / w) / (9 / 16)
    out = []
    for i in idx:
        fr = []
        for hnd in range(2):
            pts = s[i, hnd * 21:(hnd + 1) * 21]
            if np.isnan(pts[0, 0]):
                fr.append(None)
            else:
                p = pts.copy(); p[:, 1] *= k
                fr.append(np.round(p, 4).tolist())
        out.append(fr)
    return out, s, idx


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", required=True)
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    work = Path(a.work); (work / "vid").mkdir(parents=True, exist_ok=True)
    (work / "prev").mkdir(exist_ok=True)
    catalog = json.load(open(a.catalog, encoding="utf8"))
    pslw = json.load(open(ASSETS / "pslw.json", encoding="utf8"))
    videos = json.load(open(ASSETS / "psl_videos.json", encoding="utf8"))
    labels, report = {}, {}
    only = set(a.only.split(",")) if a.only else None
    for key, (slug, en) in WANT.items():
        if only and key not in only:
            continue
        if key in pslw["words"]:
            report[key] = "already exists"; continue
        try:
            url = find_page(catalog, slug)
            if not url:
                report[key] = "no page"; continue
            mp4, ur = page_info(url)
            if not mp4:
                report[key] = "no video"; continue
            f = work / "vid" / f"{key}.mp4"
            if not f.exists():
                f.write_bytes(requests.get(mp4, headers=H, timeout=120).content)
            seq, w, h, fps, _ = extract(f)
            n_hand = int((~np.isnan(seq[:, 0, 0])).sum() + (~np.isnan(seq[:, 21, 0])).sum())
            present = int(((~np.isnan(seq[:, 0, 0])) | (~np.isnan(seq[:, 21, 0]))).sum())
            frac = present / len(seq)
            seg, sa, sb = first_segment(seq)
            clip, s, idx = to_clip(seg, w, h)
            if present < 5:
                report[key] = f"too few hand frames ({present}/{len(seq)})"; continue
            pslw["words"][key] = {"frames": clip}
            videos[key] = mp4
            labels[key] = {"en": en, "ur": ur, "slug": slug, "page": url}
            report[key] = f"ok hands in {present}/{len(seq)} frames ({frac:.0%}) {w}x{h}"
            # preview: 4 frames across the chosen segment with landmarks drawn
            cap = cv2.VideoCapture(str(f)); tiles = []
            for fi in np.linspace(sa, sb, 4).astype(int):
                cap.set(cv2.CAP_PROP_POS_FRAMES, int(fi)); ok, im = cap.read()
                if not ok:
                    continue
                for pt in seq[fi]:
                    if not np.isnan(pt[0]):
                        cv2.circle(im, (int(pt[0] * w), int(pt[1] * h)), 5, (0, 255, 0), -1)
                tiles.append(cv2.resize(im, (320, int(320 * h / w))))
            cap.release()
            if tiles:
                cv2.imwrite(str(work / "prev" / f"{key}.jpg"), np.hstack(tiles))
            report[key] += f" seg {sa}-{sb} of {len(seq)}"
        except Exception as e:  # keep going, report at the end
            report[key] = f"ERROR {e}"
        print(key, "->", report[key], flush=True)
    (ASSETS / "pslw.json").write_text(
        json.dumps(pslw, separators=(",", ":"), ensure_ascii=False), encoding="utf8")
    (ASSETS / "psl_videos.json").write_text(
        json.dumps(videos, indent=1, ensure_ascii=False), encoding="utf8")
    out = HERE / "output"; out.mkdir(exist_ok=True)
    old = {}
    if (out / "psl_new_labels.json").exists():
        old = json.load(open(out / "psl_new_labels.json", encoding="utf8"))
    old.update(labels)
    (out / "psl_new_labels.json").write_text(
        json.dumps(old, indent=1, ensure_ascii=False), encoding="utf8")
    json.dump(report, open(work / "report.json", "w", encoding="utf8"), indent=1)


if __name__ == "__main__":
    main()
