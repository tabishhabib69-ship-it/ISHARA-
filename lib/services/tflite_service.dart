import 'dart:convert';
import 'package:flutter/services.dart';

enum SignLanguage { asl, psl, numbers }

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

  Future<void> loadModel(SignLanguage lang) async {
    _currentLang = lang;
    _isLoaded = true;
  }

  Future<PredictionResult> predictAsync(List<double> features) async {
    try {
      final result = await _channel.invokeMethod<String>('runInference', {
        'lang': _currentLang == SignLanguage.psl
            ? 'psl'
            : (_currentLang == SignLanguage.numbers ? 'num' : 'asl'),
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

  PredictionResult predict(List<double> features) {
    throw UnsupportedError('Use predictAsync() — inference runs in Kotlin');
  }

  void dispose() { _isLoaded = false; }
}
