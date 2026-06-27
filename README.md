# Signora

**Signora** is a real-time, offline-capable sign language recognition system built with Flutter, MediaPipe, and TensorFlow Lite. The app recognizes hand signs from a live camera feed and converts them into readable text, supporting **American Sign Language (ASL)**, **Pakistan Sign Language (PSL / Urdu)**, and **numeric signs (0–9)**.

The project is designed as a lightweight mobile-first AI solution for accessibility, communication support, and sign language learning.

---

## Table of Contents

- [Overview](#overview)
- [Key Features](#key-features)
- [Supported Recognition Modes](#supported-recognition-modes)
- [System Architecture](#system-architecture)
- [AI/ML Model](#aiml-model)
- [Data Preprocessing Pipeline](#data-preprocessing-pipeline)
- [Real-Time App Workflow](#real-time-app-workflow)
- [Tech Stack](#tech-stack)
- [Project Structure](#project-structure)
- [Android Requirements](#android-requirements)
- [Setup Instructions](#setup-instructions)
- [Run the App](#run-the-app)
- [Build APK](#build-apk)
- [Build App Bundle for Play Store](#build-app-bundle-for-play-store)
- [Performance Summary](#performance-summary)
- [Limitations](#limitations)
- [Future Improvements](#future-improvements)
- [License](#license)

---

## Overview

Signora uses a hybrid AI pipeline:

1. **MediaPipe Hands** detects the hand and extracts 21 3D landmarks.
2. A custom feature extractor converts landmarks into a **99-dimensional feature vector**.
3. A lightweight **Residual MLP** model classifies the sign.
4. A post-processing pipeline applies confidence filtering, smoothing, and debounce logic.
5. The recognized sign is displayed, appended to text, optionally spoken using TTS, and saved to history.

All ML inference runs **fully on-device** using TensorFlow Lite, so the recognition feature does not require an internet connection.

---

## Key Features

- Real-time sign language recognition using the device camera
- Offline AI inference using TensorFlow Lite models
- Support for ASL, PSL/Urdu, and numeric hand signs
- MediaPipe-based hand landmark detection
- Lightweight Residual MLP architecture
- Confidence-based prediction filtering
- Temporal prediction smoothing to reduce flickering predictions
- Text-to-speech output support
- Firebase integration for authentication, user profiles, and optional history/storage features
- Android-focused Flutter deployment

---

## Supported Recognition Modes

| Mode | Language | Classes | Target Users |
|---|---|---:|---|
| ASL | American Sign Language | 29 | International users |
| PSL | Pakistan Sign Language / Urdu | 40 | Pakistani users |
| Digits | Numeric signs | 10 | Universal users |

---

## System Architecture

```text
Camera Feed
    ↓
MediaPipe Hand Detection
    ↓
21 × 3D Hand Landmarks
    ↓
Feature Engineering
    ↓
99-Dimensional Feature Vector
    ↓
TFLite INT8 Residual MLP Model
    ↓
Confidence Filtering + Prediction Smoothing
    ↓
Recognized Sign
    ↓
Text Output + TTS + Optional History
```

The system separates camera processing, landmark extraction, inference, and UI updates to keep the app responsive during real-time recognition.

---

## AI/ML Model

### Model Type

The recognition model is a **Residual MLP** implemented using a feed-forward neural network with skip connections.

### Why Residual MLP?

The model uses engineered hand-geometry features instead of raw images. Because the input is structured numerical landmark data, a CNN or Vision Transformer would be unnecessarily heavy. The Residual MLP provides a strong balance between accuracy, speed, and mobile efficiency.

### Model Input

```text
Shape: (1, 99)
Type : float32
Source: MediaPipe landmarks → feature extractor → normalizer
```

### Model Output

```text
Shape: (1, number_of_classes)
Type : softmax probabilities
Result: highest-probability class is selected as the predicted sign
```

### Deployed Models

| Model File | Purpose | Approx. Size |
|---|---|---:|
| `signora_asl.tflite` | ASL recognition | ~253 KB |
| `signora_psl.tflite` | PSL/Urdu recognition | ~254 KB |
| `signora_num.tflite` | Digit recognition | ~252 KB |

---

## Data Preprocessing Pipeline

The preprocessing pipeline converts raw sign images into model-ready numerical features.

```text
Raw Dataset
    ↓
MediaPipe Landmark Extraction
    ↓
Wrist-Origin Normalization
    ↓
Palm-Scale Normalization
    ↓
Feature Extraction
    ↓
Train / Validation / Test Split
    ↓
Training-Set Augmentation
    ↓
Model Training
```

### Feature Vector Breakdown

| Feature Type | Count | Description |
|---|---:|---|
| Raw coordinates | 63 | 21 landmarks × x, y, z |
| Joint angles | 15 | Finger and palm joint geometry |
| Inter-landmark distances | 18 | Euclidean distances between key landmark pairs |
| Palm orientation | 3 | Roll, pitch, and yaw values |
| **Total** | **99** | Final model input vector |

---

## Real-Time App Workflow

```text
User shows a hand sign
    ↓
Flutter CameraController captures frame
    ↓
Android native layer processes MediaPipe landmarks
    ↓
Feature extractor creates 99 float values
    ↓
TFLite model predicts sign probabilities
    ↓
PredictionSmoother validates repeated predictions
    ↓
Final sign is shown in the UI
```

The app uses a smoothing mechanism to avoid unstable single-frame predictions. A sign is accepted only after repeated high-confidence predictions.

---

## Tech Stack

### Mobile Application

- Flutter
- Dart
- Android Kotlin
- MethodChannel for native Android communication
- Firebase Authentication
- Cloud Firestore
- Firebase Storage
- Text-to-Speech
- Flutter Camera

### AI/ML

- TensorFlow / Keras
- TensorFlow Lite
- MediaPipe Hands
- NumPy
- OpenCV
- scikit-learn
- Pandas
- Matplotlib / Seaborn

### Android Build

- Kotlin DSL Gradle files
- Android Gradle Plugin
- NDK Side by Side
- CMake
- Java 17

---

## Project Structure

```text
signora/
├── android/
│   └── app/
│       ├── build.gradle.kts
│       └── google-services.json (Add your own)
├── assets/
│   └── models/
│       ├── signora_asl.tflite
│       ├── signora_psl.tflite
│       └── signora_num.tflite
├── ios/
├── lib/
│   ├── core/
│   ├── screens/
│   ├── services/
│   ├── widgets/
│   └── main.dart
├── pubspec.yaml
└── README.md
```

Recommended future organization:

```text
lib/
├── core/
│   ├── services/
│   ├── theme/
│   └── widgets/
├── features/
│   ├── auth/
│   ├── translation/
│   ├── profile/
│   └── settings/
├── services/
└── main.dart
```

---

## Android Requirements

Before building the app, make sure your Android environment is configured properly.

Recommended setup:

| Tool | Recommended Version |
|---|---|
| Java / JDK | JDK 17 |
| Android SDK | Installed through Android Studio |
| NDK | Match the version in `android/app/build.gradle.kts` |
| CMake | 3.22.1 or Android Studio default |
| Flutter SDK | Stable channel |

Check Java:

```bash
java -version
echo $JAVA_HOME
```

Check installed NDK versions:

```bash
ls ~/Library/Android/sdk/ndk
```

---

## Setup Instructions

### 1. Firebase Configuration

Since this is a public repository, the Firebase configuration files are **not** included. You must set up your own Firebase project:

1.  Go to the [Firebase Console](https://console.firebase.google.com/).
2.  Create a new project named **Signora**.
3.  Add an **Android app** with the package name (e.g., `com.example.signora`).
4.  Download the `google-services.json` file and place it in the `android/app/` directory.
5.  (Optional) Add an **iOS app**, download `GoogleService-Info.plist`, and place it in `ios/Runner/`.
6.  Enable **Authentication** (Phone, Google, Email) and **Cloud Firestore** in the Firebase console.

### 2. General Setup

Clone the repository or open the project folder that directly contains `pubspec.yaml`.

```bash
cd "/Users/basheerkhansallar/Signora FYP Project/signora/signora"
```

Install dependencies:

```bash
flutter pub get
```

Clean previous builds:

```bash
flutter clean
flutter pub get
```

Check connected devices:

```bash
flutter devices
```

---
## Private Model Files

The TensorFlow Lite model files and MediaPipe task file are not included in this public repository because they are private FYP assets. To run the full app, place the required model files inside:

`android/app/src/main/assets/`

Required files:
- `hand_landmarker.task`
- `signora_asl.tflite`
- `signora_asl_labels.txt`
- `signora_psl.tflite`
- `signora_psl_labels.txt`
- `signora_num.tflite`
- `signora_num_labels.txt`

## Run the App

Run on the selected device or emulator:

```bash
flutter run
```

Run on Android emulator specifically:

```bash
flutter run -d emulator
```

If Gradle cache issues occur, clean Android build files:

```bash
cd android
./gradlew clean
cd ..
flutter run
```

---

## Build APK

For demo, testing, or manual installation on Android phones:

```bash
flutter build apk --release
```

APK output path:

```text
build/app/outputs/flutter-apk/app-release.apk
```

To open the output folder on macOS:

```bash
open build/app/outputs/flutter-apk
```

### Split APKs by ABI

To reduce APK size:

```bash
flutter build apk --split-per-abi
```

Output files:

```text
app-arm64-v8a-release.apk
app-armeabi-v7a-release.apk
app-x86_64-release.apk
```

For most modern Android phones, use:

```text
app-arm64-v8a-release.apk
```

---

## Build App Bundle for Play Store

For Google Play Store publishing, build an Android App Bundle:

```bash
flutter build appbundle --release
```

AAB output path:

```text
build/app/outputs/bundle/release/app-release.aab
```

> Note: `.aab` files are uploaded to Google Play Console and are not directly installed on Android phones like `.apk` files.

---

## Performance Summary

| Component | Approximate Performance |
|---|---:|
| MediaPipe hand detection | ~10–20 ms |
| Feature extraction | < 1 ms |
| TFLite inference | ~1–3 ms |
| Post-processing | < 1 ms |
| End-to-end frame processing | ~12–25 ms |
| User-perceived response | ~0.5–1.5 seconds |

The app’s response time is mainly affected by prediction smoothing and debounce logic, not raw model inference.

---

## Current Limitations

- Supports single-hand signs only
- Dynamic signs require additional temporal modeling
- Recognition may degrade in very poor lighting
- Hand must be clearly visible to the camera
- Extreme hand angles may reduce prediction confidence
- Firebase features require internet, but ML recognition itself works offline

---

## Future Improvements

- Add two-hand sign recognition
- Improve support for dynamic signs using temporal models
- Add more PSL vocabulary and sentence-level recognition
- Add user-guided training or personalization
- Improve UI accessibility for deaf and hard-of-hearing users
- Add Play Store-ready release signing and deployment pipeline
- Add automated tests for services, inference pipeline, and UI flows
---

## License

This project was developed as a Final Year Project for academic evaluation.

---

## Acknowledgements

Signora was developed as an AI-powered accessibility project for real-time sign language recognition. The system combines Flutter mobile development, MediaPipe hand tracking, TensorFlow Lite deployment, and Firebase-backed app features.
