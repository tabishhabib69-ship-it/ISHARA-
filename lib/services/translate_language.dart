import 'package:flutter/foundation.dart';
import 'tflite_service.dart';

/// The sign language the translate screen should use. Shared between the Home
/// hero (English / Urdu toggle) and the camera screen, so the choice made on
/// Home is what opens when the user taps "Start Signing".
final ValueNotifier<SignLanguage> selectedSignLanguage =
    ValueNotifier(SignLanguage.asl);

extension SignLanguageUrdu on SignLanguage {
  bool get isUrduFamily => this == SignLanguage.psl || this == SignLanguage.pslWords;
}
