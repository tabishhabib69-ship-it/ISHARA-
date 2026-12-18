import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/camera_guidance.dart';
import '../services/landmark_processor.dart';
import '../widgets/camera_guidance_overlay.dart';
import '../services/prediction_smoother.dart';
import '../services/tflite_service.dart';
import '../learning/curriculum.dart';
import '../learning/learning_progress_service.dart';
import '../theme/app_colors.dart';

/// Practice mode: the user copies one [target] sign in front of the camera
/// and the app says whether it is right or wrong.
class PracticeScreen extends StatefulWidget {
  final SignLanguage language;
  final String target; // "A", "5" or an Urdu letter
  final String? imagePath; // reference picture
  /// Show a "Next sign" button once the sign is correct.
  final bool hasNext;
  const PracticeScreen({
    super.key,
    required this.language,
    required this.target,
    this.imagePath,
    this.hasNext = false,
  });

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

enum _Verdict { none, noHand, reading, correct, wrong }

class _PracticeScreenState extends State<PracticeScreen> {
  static const _channel = MethodChannel('com.example.signora/hand_landmark');

  CameraController? _camera;
  final SignoraInferenceService _inference = SignoraInferenceService();
  late final PredictionSmoother _smoother = widget.language == SignLanguage.psl
      ? PredictionSmoother(bufferSize: 6, minVoteCount: 5, confThreshold: 0.80)
      : PredictionSmoother(bufferSize: 4, minVoteCount: 3);

  final CameraGuidanceController _guidance = CameraGuidanceController();
  bool _ready = false;
  bool _denied = false;
  bool _modelMissing = false;
  int _inFlight = 0;
  _Verdict _verdict = _Verdict.none;
  DateTime? _lastWrongAt;
  final Map<String, String> _urduByLabel = {}; // Roman label -> Urdu letter
  String _shown = ''; // what the user is actually showing (for "wrong")

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) setState(() => _denied = true);
      return;
    }
    final ok = await _inference.loadModel(widget.language);
    if (!ok) {
      if (mounted) setState(() => _modelMissing = true);
      return;
    }
    final cams = await availableCameras();
    if (cams.isEmpty) return;
    // Back camera, same as the Translate screen the models were tested with
    // (a mirrored front image can be misread).
    final desc = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first);
    final c = CameraController(desc, ResolutionPreset.medium,
        enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
    await c.initialize();
    if (!mounted) {
      await c.dispose();
      return;
    }
    _camera = c;
    await c.startImageStream(_onFrame);
    setState(() => _ready = true);
  }

  void _onFrame(CameraImage image) {
    if (_inFlight >= 2) return;
    _analyse(image);
  }

  Future<void> _analyse(CameraImage image) async {
    final cam = _camera;
    if (cam == null) return;
    if (_verdict == _Verdict.correct) return; // done: wait for Next / Retry
    _inFlight++;
    try {
      final p = image.planes;
      final result = await _channel.invokeMethod<String>('detectLandmarksYuv', {
        'width': image.width,
        'height': image.height,
        'rotation': cam.description.sensorOrientation,
        'y': p[0].bytes,
        'u': p[1].bytes,
        'v': p[2].bytes,
        'yRowStride': p[0].bytesPerRow,
        'uvRowStride': p[1].bytesPerRow,
        'uvPixelStride': p[1].bytesPerPixel ?? 1,
      }).timeout(const Duration(seconds: 20));
      if (!mounted) return;
      _guidance.onResult(result);
      if (result == null) {
        _smoother.reset();
        setState(() => _verdict = _Verdict.noHand);
        return;
      }
      final json = jsonDecode(result) as Map<String, dynamic>;
      final landmarks = [
        for (final pt in json['landmarks'] as List)
          HandLandmark((pt['x'] as num).toDouble(), (pt['y'] as num).toDouble(),
              (pt['z'] as num).toDouble())
      ];
      final features = LandmarkProcessor.process(landmarks);
      if (features == null) return;
      final pred = await _inference.predictAsync(features);
      if (pred.isValid && pred.urduChar != null) {
        _urduByLabel[pred.label] = pred.urduChar!;
      }
      final s = _smoother.update(
        label: pred.isValid ? pred.label : PredictionSmoother.uncertain,
        confidence: pred.confidence,
        isHand: true,
      );
      if (!mounted) return;
      if (!s.isStable ||
          s.label == PredictionSmoother.uncertain ||
          s.label == 'nothing') {
        if (_verdict != _Verdict.correct) {
          setState(() => _verdict = _Verdict.reading);
        }
        return;
      }
      final shown = widget.language == SignLanguage.psl
          ? (_urduByLabel[s.label] ?? s.label)
          : s.label;
      final right = shown.toLowerCase() == widget.target.toLowerCase();
      if (right) HapticFeedback.lightImpact(); // once: the camera stops judging after this
      // Log one attempt per verdict (a held wrong sign must not count every frame).
      // Wrong readings flicker while the hand moves, so space them 4 s apart.
      final now = DateTime.now();
      final spaced = _lastWrongAt == null ||
          now.difference(_lastWrongAt!) > const Duration(seconds: 4);
      if (!right && spaced) _lastWrongAt = now;
      if (right || (_verdict != _Verdict.wrong && spaced)) {
        LearningProgressService.instance.recordAttempt(
            pathLangFor(widget.language), widget.target,
            correct: right);
      }
      setState(() {
        _shown = shown;
        _verdict = right ? _Verdict.correct : _Verdict.wrong;
      });
    } catch (_) {
      // dropped frame
    } finally {
      _inFlight--;
    }
  }

  @override
  void dispose() {
    _guidance.dispose();
    final c = _camera;
    _camera = null;
    if (c != null) {
      Future(() async {
        try {
          if (c.value.isStreamingImages) await c.stopImageStream();
        } catch (_) {}
        await c.dispose();
      });
    }
    super.dispose();
  }

  ({Color color, IconData icon, String text}) get _banner => switch (_verdict) {
        _Verdict.correct => (
            color: const Color(0xFF2E9E5B),
            icon: Icons.check_circle_rounded,
            text: 'Correct! That is "${widget.target}"'
          ),
        _Verdict.wrong => (
            color: const Color(0xFFD64545),
            icon: Icons.cancel_rounded,
            text: 'Wrong sign — you showed "$_shown". Try again'
          ),
        _Verdict.reading => (
            color: const Color(0xFF5B6070),
            icon: Icons.hourglass_top_rounded,
            text: 'Hold the sign steady…'
          ),
        _Verdict.noHand => (
            color: const Color(0xFF5B6070),
            icon: Icons.back_hand_outlined,
            text: 'No hand detected — show your hand clearly'
          ),
        _Verdict.none => (
            color: const Color(0xFF5B6070),
            icon: Icons.back_hand_outlined,
            text: 'Show the sign to the camera'
          ),
      };

  void _retry() {
    _smoother.reset();
    setState(() => _verdict = _Verdict.none);
  }

  @override
  Widget build(BuildContext context) {
    final b = _banner;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Colors.white : const Color(0xFF1B2236);
    final sub = dark ? Colors.white60 : const Color(0xFF5B6070);
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF10172A) : const Color(0xFFF4F5FF),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: fg,
        elevation: 0,
        title: const Text('Practice',
            style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  if (widget.imagePath != null)
                    Container(
                      width: 84,
                      height: 84,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: dark ? Colors.white.withValues(alpha: 0.1) : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: dark ? null : Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
                      ),
                      child: Image.asset(widget.imagePath!, fit: BoxFit.contain),
                    ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Make this sign',
                            style: TextStyle(
                                color: sub,
                                fontFamily: 'Poppins',
                                fontSize: 12)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(widget.target,
                            maxLines: 1,
                            style: TextStyle(
                                color: fg,
                                fontFamily: 'Poppins',
                                fontWeight: FontWeight.w800,
                                fontSize: 40)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    color: Colors.black,
                    width: double.infinity,
                    child: _denied
                        ? _msg('Camera permission is needed to practise.')
                        : _modelMissing
                            ? _msg('Model for this language is not installed.')
                            : !_ready
                                ? const Center(
                                    child: CircularProgressIndicator())
                                : Stack(fit: StackFit.expand, children: [
                                    FittedBox(
                                      fit: BoxFit.cover,
                                      clipBehavior: Clip.hardEdge,
                                      child: SizedBox(
                                        width: _camera!.value.previewSize!.height,
                                        height: _camera!.value.previewSize!.width,
                                        child: CameraPreview(_camera!),
                                      ),
                                    ),
                                    Positioned(
                                      top: 12,
                                      left: 12,
                                      right: 12,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: CameraGuidanceOverlay(
                                            controller: _guidance),
                                      ),
                                    ),
                                  ]),
                  ),
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: b.color,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(b.icon, color: Colors.white, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(b.text,
                            style: const TextStyle(
                                color: Colors.white,
                                fontFamily: 'Poppins',
                                fontWeight: FontWeight.w600,
                                fontSize: 15)),
                      ),
                    ],
                  ),
                  if (_verdict == _Verdict.correct) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _retry,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white70),
                            ),
                            child: const Text('Try again'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => Navigator.pop(context, true),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF2E9E5B),
                            ),
                            icon: Icon(widget.hasNext
                                ? Icons.arrow_forward_rounded
                                : Icons.check_rounded),
                            label: Text(widget.hasNext ? 'Next sign' : 'Done'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _msg(String t) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(t,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textLight)),
        ),
      );
}
