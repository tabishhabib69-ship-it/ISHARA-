# Ishara – developer setup

Ishara (code name Signora) is a Flutter app that turns sign language (ASL and PSL letters, numbers and words) into text and speech, fully on the phone.

## 1. Private files in this repo

This repo is private, so it also holds files that `.gitignore` normally keeps out: the Firebase config (`android/app/google-services.json`, `lib/firebase_options.dart`), the MediaPipe hand model (`hand_landmarker.task`) and the five trained models with their labels (`android/app/src/main/assets/signora_*.tflite`, `*_labels.txt`). They were added with `git add -f`.

If this repo is ever made public, remove these files from it (and from its history) first.

## 2. Run the app

Built with Flutter 3.47 (stable). Android only for now: the camera and AI code is native Kotlin.

```
flutter pub get
flutter run            # phone connected with USB debugging on
flutter build apk --release
```

## 3. Where things are

| Path | What |
| --- | --- |
| `lib/screens/` | All screens (home, camera, learn, history, profile) |
| `lib/screens/camera_translate_screen.dart` | Live translation, letter smoothing, word clips |
| `lib/services/word_features.dart` | Word features, must match `ml/words_features.py` |
| `lib/services/word_labels.dart` | Word display names, PSL Urdu words, hidden words |
| `lib/theme/app_colors.dart`, `lib/widgets/glass.dart` | Colours and glass widgets |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Camera frames to MediaPipe hand landmarks and TFLite inference |
| `assets/word_signs/` | Recorded example of each word, used for the Learn animations |
| `ml/` | Training scripts (Python) |
| `test/` | Parity tests: Dart features must equal the Python ones |

Backend: Firebase (Authentication, Cloud Firestore for history, Crashlytics, Cloud Messaging). Firestore rules are in `firestore.rules`.

## 4. Retrain the models (optional)

```
cd ml
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
```

Datasets (download into `ml/data/`, which is git-ignored):

| Model | Dataset |
| --- | --- |
| ASL letters | Kaggle `grassknoted/asl-alphabet` |
| Numbers | GitHub `ardamavi/Sign-Language-Digits-Dataset` |
| PSL letters | Kaggle `jalalkhan912/pakistani-sign-language` + `hasaniqbal777/pakistan-sign-language` |
| ASL words | Kaggle `markwijkhuizen/gislr-dataset-public` |
| PSL words | Kaggle `mohib123456/dynamic-word-level-pakistan-sign-language-dataset` |

Steps:

1. Letters / numbers: `python extract_landmarks.py --data <image folder>`, then `python train.py --lang asl` (or `num`, `psl`).
2. ASL words: `python gislr_prep.py`, then `python words_train.py --data data/asl_words.pkl --name aslw`.
3. PSL words: `python psl_words_prep.py`, then `python words_train.py --data data/psl_words.pkl --name pslw`.
4. After changing word features, run `python make_word_parity_fixture.py` and `flutter test test/word_parity_test.dart`.

The training scripts copy the new `.tflite` and labels into `android/app/src/main/assets/` (use `--no-install` to skip).

## 5. Current accuracy

| Model | Test accuracy |
| --- | --- |
| ASL letters | 98.6% (same dataset) |
| Numbers | 98.5% (same dataset) |
| PSL letters | 99.5% (both sets mixed), 79.2% on a new set of signers |
| ASL words (51) | 70.0% top-1, 89.0% top-3 on unseen signers |
| PSL words (73) | 98.4% top-1 (random split) |
