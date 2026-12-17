import 'dart:convert';
import 'package:flutter/services.dart';

enum SignLanguage { asl, psl, numbers, aslWords, pslWords, gestures }

extension SignLanguageInfo on SignLanguage {
  /// Model key used by the native side (signora_<code>.tflite).
  String get code => switch (this) {
        SignLanguage.asl => 'asl',
        SignLanguage.psl => 'psl',
        SignLanguage.numbers => 'num',
        SignLanguage.aslWords => 'aslw',
        SignLanguage.pslWords => 'pslw',
        SignLanguage.gestures => 'gest',
      };

  /// Word models classify a whole movement clip instead of one frame.
  bool get isWords => this == SignLanguage.aslWords || this == SignLanguage.pslWords;

  /// Hands the word model reads (the ASL word data has only the main hand).
  int get wordHands => this == SignLanguage.pslWords ? 2 : 1;
}

class WordGuess {
  final String label;
  final double confidence;
  const WordGuess(this.label, this.confidence);
}

class PredictionResult {
  final String label;
  final double confidence;
  final String? urduChar;
  final bool isValid;

  const PredictionResult({
    required this.label,
    required this.confidence,
    this.urduChar,
    this.isValid = true,
  });

  factory PredictionResult.uncertain(double confidence) => PredictionResult(
        label: 'uncertain',
        confidence: confidence,
        isValid: false,
      );

  factory PredictionResult.noHand() => const PredictionResult(
        label: 'no_hand',
        confidence: 0.0,
        isValid: false,
      );
}

class SignoraInferenceService {
  static const _channel = MethodChannel('com.example.signora/hand_landmark');
  SignLanguage _currentLang = SignLanguage.asl;
  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;

  /// Selects [lang] and returns whether its model file is installed on the
  /// device (the .tflite files are not shipped with the repo).
  Future<bool> loadModel(SignLanguage lang) async {
    _currentLang = lang;
    _isLoaded = await isModelAvailable(lang);
    return _isLoaded;
  }

  /// Whether [lang]'s model is installed, without selecting it.
  Future<bool> isModelAvailable(SignLanguage lang) async {
    try {
      final ok = await _channel.invokeMethod<bool>('modelAvailable', {'lang': lang.code});
      return ok ?? false;
    } catch (_) {
      return false; // e.g. web/desktop, where there is no native side
    }
  }

  Future<PredictionResult> predictAsync(List<double> features) async {
    try {
      final result = await _channel.invokeMethod<String>('runInference', {
        'lang': _currentLang.code,
        'features': features,
      });
      if (result == null) return PredictionResult.noHand();
      final json = jsonDecode(result) as Map<String, dynamic>;
      if (json.containsKey('error')) return PredictionResult.noHand();
      final label = json['label'] as String;
      final confidence = (json['confidence'] as num).toDouble();
      final urduChar = json['urduChar'] as String?;
      if (confidence < 0.40 || label == 'uncertain') {
        return PredictionResult.uncertain(confidence);
      }
      return PredictionResult(label: label, confidence: confidence, urduChar: urduChar, isValid: true);
    } catch (e) {
      return PredictionResult.noHand();
    }
  }

  /// Classify one word clip ([frames] x feature-dim values). Best guess first.
  Future<List<WordGuess>> predictWordAsync(List<double> features, int frames) async {
    try {
      final result = await _channel.invokeMethod<String>('runWordInference', {
        'lang': _currentLang.code,
        'frames': frames,
        'features': features,
      });
      if (result == null) return const [];
      final top = (jsonDecode(result) as Map<String, dynamic>)['top'] as List<dynamic>;
      return top.map((e) {
        final p = e as List<dynamic>;
        return WordGuess(p[0] as String, (p[1] as num).toDouble());
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  PredictionResult predict(List<double> features) {
    throw UnsupportedError('Use predictAsync() — inference runs in Kotlin');
  }

  void dispose() { _isLoaded = false; }
}
