import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:permission_handler/permission_handler.dart';
import '../theme/app_colors.dart';
import '../widgets/glass.dart';
import '../widgets/custom_error_ui.dart';
import '../services/tflite_service.dart';
import '../services/landmark_processor.dart';
import '../services/prediction_smoother.dart';
import '../services/cloud_tts_service.dart';
import '../services/voice_guide_service.dart';
import '../services/word_features.dart';
import '../services/word_labels.dart';

class CameraTranslateScreen extends StatefulWidget {
  const CameraTranslateScreen({super.key});
  @override
  State<CameraTranslateScreen> createState() => _CameraTranslateScreenState();
}

class _CameraTranslateScreenState extends State<CameraTranslateScreen> {
  static const _landmarkChannel = MethodChannel('com.example.signora/hand_landmark');

  CameraController? _cameraController;
  List<CameraDescription> _cameras = [];
  bool _isCameraReady = false;
  bool _permissionGranted = false;
  bool _isTranslating = false;
  bool _isFlashOn = false;
  // Frames being analysed right now. Two may be in flight so the next frame's
  // bytes travel to the native side while the previous one is still detected.
  int _inFlight = 0;
  static const _maxInFlight = 2;
  int _selectedCameraIndex = 0;

  // The output text lives in this controller so the box is fully editable:
  // signs auto-append here, and the user can also edit it or type their own
  // text to speak. _translatedText reads/writes through the controller, so all
  // existing logic (auto-add, save, clear) keeps working unchanged.
  final TextEditingController _outputController = TextEditingController();
  String get _translatedText => _outputController.text;
  set _translatedText(String v) => _outputController.value = TextEditingValue(
        text: v,
        selection: TextSelection.collapsed(offset: v.length),
      );
  String _currentSign = '';
  // Auto-add: the last sign committed to the sentence + when, so the same sign
  // held continuously isn't spammed and transitions don't double-commit.
  String _lastCommitted = '';
  DateTime _lastCommitTime = DateTime.fromMillisecondsSinceEpoch(0);
  double _confidence = 0.0;
  bool _isSaved = false;
  String _statusMessage = 'Position hand in camera view';
  String _lastError = '';

  final SignoraInferenceService _inferenceService = SignoraInferenceService();
  // Temporal majority-vote smoother — balanced window (3 of the last 4): fast
  // enough for real-time auto-add, but accurate enough to reject misreads.
  final PredictionSmoother _smoother =
      PredictionSmoother(bufferSize: 4, minVoteCount: 3);
  SignLanguage _selectedLanguage = SignLanguage.asl;
  bool _mlReady = false;
  bool _modelMissing = false; // the selected language's .tflite isn't installed
  // Languages whose model isn't installed — their chips show "Soon".
  final Set<SignLanguage> _unavailable = {};

  // ── Word mode (dynamic signs) ────────────────────────────────────────────
  // Frames are collected while hands are visible. While signing, the latest
  // ~2 s are classified every few frames and a word is added as soon as two
  // checks in a row agree with high confidence. If that never happens, the
  // whole clip is classified once the hands drop.
  final List<List<List<List<double>>?>> _clip = [];
  DateTime _lastHandTime = DateTime.now();
  DateTime _wordCooldownUntil = DateTime.fromMillisecondsSinceEpoch(0);
  int _framesSinceTry = 0;
  bool _wordBusy = false;
  // Other likely words for the last added word; tap one to swap it in.
  List<WordGuess> _wordAlternatives = const [];
  String _lastWordText = '';
  static const _wordEndGapMs = 450;      // hands gone this long → sign finished
  static const _wordMaxFrames = 45;      // ~6 s: classify even if hands stay up
  static const _wordPeekEvery = 5;       // frames between "maybe…" previews
  static const _wordMinConfidence = 0.40;

  static String _languageName(SignLanguage l) => switch (l) {
        SignLanguage.asl => 'English',
        SignLanguage.numbers => 'Numbers',
        SignLanguage.psl => 'Urdu',
        SignLanguage.aslWords => 'ASL Words',
        SignLanguage.pslWords => 'PSL Words',
      };



  Future<void> _checkAvailableModels() async {
    for (final lang in SignLanguage.values) {
      final ok = await _inferenceService.isModelAvailable(lang);
      if (!ok) _unavailable.add(lang);
    }
    if (mounted) setState(() {});
  }

  // ── Text-to-Speech (premium cloud voice + on-device fallback) ───────────
  final FlutterTts _tts = FlutterTts();
  final CloudTtsService _cloudTts = CloudTtsService();
  bool _isSpeaking = false;
  bool _isPaused = false;
  List<String> _speechChunks = [];
  int _currentChunkIndex = 0;
  bool _isUrduSpeech = false;
  double _speechRate = 0.52; // Slow=0.38, Normal=0.52, Fast=0.75

  @override
  void initState() {
    super.initState();
    _requestCameraPermission();
    _loadModel();
    _checkAvailableModels();
    _initTts();
  }

  Future<void> _initTts() async {
    await _tts.awaitSpeakCompletion(true);

    // Prefer Google TTS engine (best quality on Android — beats Samsung/MIUI
    // defaults). Silently ignored if it is not installed on this device.
    await _tts.setSharedInstance(true);
    try {
      final engines = await _tts.getEngines as List?;
      const googleEngine = 'com.google.android.tts';
      if (engines != null && engines.contains(googleEngine)) {
        await _tts.setEngine(googleEngine);
      }
    } catch (_) {}

    _tts.setStartHandler(() {
      if (mounted) setState(() => _isSpeaking = true);
    });
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _tts.setCancelHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _tts.setErrorHandler((_) {
      if (mounted) setState(() => _isSpeaking = false);
    });
    // Cloud playback finished → reset the speaking state.
    _cloudTts.onComplete.listen((_) {
      if (mounted) setState(() => _isSpeaking = false);
    });
  }

  // ── Speak entry point (handles fresh start, pause, resume) ─────────────
  Future<void> _speakText() async {
    final text = _outputController.text.trim();
    if (text.isEmpty) {
      CustomErrorUI.showSnackBar(context, 'Nothing to speak yet — sign or type some text first');
      return;
    }

    if (_isSpeaking) {
      // Pause: stop engine, keep chunk position.
      await _tts.stop();
      await _cloudTts.stop();
      if (mounted) setState(() { _isSpeaking = false; _isPaused = true; });
      return;
    }

    if (_isPaused) {
      // Resume from where we paused.
      if (mounted) setState(() => _isPaused = false);
      await _speakChunksOnDevice(_speechChunks, _currentChunkIndex, _isUrduSpeech);
      return;
    }

    // Fresh start.
    final isUrdu = RegExp(r'[؀-ۿ]').hasMatch(text);
    _isUrduSpeech = isUrdu;

    // Premium cloud TTS (no chunk/pause support — plays full text).
    if (_cloudTts.isConfigured) {
      try {
        if (mounted) setState(() => _isSpeaking = true);
        await _cloudTts.speak(text, isUrdu: isUrdu);
        return; // onComplete listener resets _isSpeaking
      } catch (_) {
        if (mounted) setState(() => _isSpeaking = false);
      }
    }

    // On-device: split into sentences for pause/resume support.
    final chunks = _splitIntoChunks(text);
    if (mounted) setState(() { _speechChunks = chunks; _currentChunkIndex = 0; });
    await _speakChunksOnDevice(chunks, 0, isUrdu);
  }

  Future<void> _stopSpeech() async {
    await _tts.stop();
    await _cloudTts.stop();
    if (mounted) {
      setState(() {
        _isSpeaking = false;
        _isPaused = false;
        _currentChunkIndex = 0;
        _speechChunks = [];
      });
    }
  }

  // Split text into sentence-level chunks so pause/resume loses at most one sentence.
  List<String> _splitIntoChunks(String text) {
    final chunks = <String>[];
    // Split on sentence-ending punctuation and newlines.
    final regex = RegExp(r'[^.!?\n]+[.!?\n]?');
    for (final m in regex.allMatches(text)) {
      final chunk = m.group(0)!.trim();
      if (chunk.isNotEmpty) chunks.add(chunk);
    }
    return chunks.isEmpty ? [text] : chunks;
  }

  Future<void> _speakChunksOnDevice(List<String> chunks, int startIndex, bool isUrdu) async {
    try {
      if (isUrdu) {
        await _setUrduVoice();
      } else {
        await _setEnglishVoice();
      }
      await _tts.setSpeechRate(_speechRate);
      await _tts.setPitch(1.05);
      await _tts.setVolume(1.0);

      for (int i = startIndex; i < chunks.length; i++) {
        if (!mounted || _isPaused) break;
        if (mounted) setState(() { _isSpeaking = true; _currentChunkIndex = i; });
        await _tts.speak(chunks[i]);
        if (!mounted || _isPaused) break;
      }

      if (mounted && !_isPaused) {
        setState(() {
          _isSpeaking = false;
          _currentChunkIndex = 0;
          _speechChunks = [];
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() { _isSpeaking = false; _isPaused = false; });
        CustomErrorUI.showSnackBar(context, 'Could not play voice: $e');
      }
    }
  }

  /// Sets the best available English voice. Prefers a female Neural/Wavenet
  /// voice from the Google engine; falls back to any en-US voice.
  Future<void> _setEnglishVoice() async {
    try {
      final voices = await _tts.getVoices as List?;
      if (voices != null) {
        // Priority list: high-quality named Google voices first.
        const preferred = [
          'en-us-x-sfg#female_2-local',   // Google Neural (warm female)
          'en-us-x-sfg-local',
          'en-us-x-iob-local',
          'en-US-language',
        ];
        for (final name in preferred) {
          final match = voices.any((v) =>
              (v is Map && (v['name'] as String?) == name));
          if (match) {
            await _tts.setVoice({'name': name, 'locale': 'en-US'});
            return;
          }
        }
        // Fallback: any en-US voice.
        final enVoice = voices.firstWhere(
          (v) => v is Map &&
              ((v['locale'] as String?) ?? '').toLowerCase().startsWith('en-us'),
          orElse: () => null,
        );
        if (enVoice != null) {
          await _tts.setVoice({
            'name': enVoice['name'] as String,
            'locale': 'en-US',
          });
          return;
        }
      }
    } catch (_) {}
    // Last resort: just set the language.
    await _tts.setLanguage('en-US');
  }

  /// Sets the best available Urdu voice. Falls back to en-US with a toast if
  /// the Urdu voice data is not installed on this device.
  Future<void> _setUrduVoice() async {
    try {
      final available = await _tts.isLanguageAvailable('ur-PK');
      if (available == true) {
        await _tts.setLanguage('ur-PK');
        return;
      }
    } catch (_) {}
    // Urdu not installed — use English and inform the user.
    await _tts.setLanguage('en-US');
    if (mounted) {
      CustomErrorUI.showSnackBar(
        context,
        'Urdu voice not installed on this device. '
        'To enable: Settings → General Management → '
        'Language & Input → Text-to-speech → Google TTS → Install Urdu voice.',
        isError: false,
      );
    }
  }

  Future<void> _loadModel() async {
    final ok = await _inferenceService.loadModel(_selectedLanguage);
    if (!mounted) return;
    setState(() {
      _mlReady = ok;
      _modelMissing = !ok;
      if (!ok) _statusMessage = 'Model for this language is not installed yet';
    });
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.request();
    if (status.isGranted) {
      _permissionGranted = true;
      await _initializeCamera();
    } else { if (mounted) setState(() => _permissionGranted = false); }
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      _selectedCameraIndex = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.back);
      if (_selectedCameraIndex == -1) _selectedCameraIndex = 0;
      await _setupCameraController(_cameras[_selectedCameraIndex]);
    } catch (e) { debugPrint('Camera init: $e'); }
  }

  Future<void> _setupCameraController(CameraDescription desc) async {
    await _stopFrameStream();
    await _cameraController?.dispose();
    // High resolution so hands further from the camera still have enough
    // pixels for MediaPipe to localise 21 landmarks (fixes "not detecting at
    // a distance"). YUV frames feed the live image stream.
    // medium (~720x480) still gives MediaPipe enough pixels (frames are
    // analysed at ~640 px anyway) and is ~3x less data per frame than high.
    _cameraController = CameraController(desc, ResolutionPreset.medium,
        enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
    await _cameraController!.initialize();
    if (!mounted) return;
    // Switching cameras mid-translation: keep analysing on the new camera.
    if (_isTranslating) _startFrameStream();
    setState(() => _isCameraReady = true);
  }

  Future<void> _toggleCamera() async {
    if (_cameras.length < 2) return;
    setState(() => _isCameraReady = false);
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _setupCameraController(_cameras[_selectedCameraIndex]);
  }

  Future<void> _toggleFlash() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;
    try {
      _isFlashOn = !_isFlashOn;
      await _cameraController!.setFlashMode(_isFlashOn ? FlashMode.torch : FlashMode.off);
      setState(() {});
    } catch (e) { debugPrint('Flash: $e'); }
  }

  void _startTranslation() {
    _smoother.reset();
    _lastCommitted = '';
    VoiceGuideService.instance.speak(
        'Translation started. Hold a sign in front of the camera and I will '
        'read each detected sign aloud.');
    setState(() { _isTranslating = true; _statusMessage = 'Scanning for hand...'; });
    // Analyse live preview frames (takePicture() costs ~3.5s per shot). The
    // _inFlight guard drops frames while two are already being analysed.
    _startFrameStream();
  }

  Future<void> _startFrameStream() async {
    final c = _cameraController;
    if (c == null || !c.value.isInitialized || c.value.isStreamingImages) return;
    try {
      await c.startImageStream(_onCameraFrame);
    } catch (e) {
      debugPrint('startImageStream: $e');
    }
  }

  Future<void> _stopFrameStream() async {
    final c = _cameraController;
    if (c == null || !c.value.isInitialized || !c.value.isStreamingImages) return;
    try {
      await c.stopImageStream();
    } catch (_) {}
  }

  void _stopTranslation() {
    _stopFrameStream();
    _smoother.reset();
    _resetWordClip(); _wordAlternatives = const []; _lastWordText = '';
    _lastCommitted = '';
    if (_isTranslating && _translatedText.trim().isNotEmpty) {
      VoiceGuideService.instance
          .speak('Translation stopped. Your text so far is: $_translatedText');
      // Auto-save the session to History so it isn't lost if Save is forgotten.
      if (!_isSaved && FirebaseAuth.instance.currentUser != null) _saveToHistory();
    }
    setState(() { _isTranslating = false; _currentSign = ''; _statusMessage = 'Position hand in camera view'; });
  }

  /// Called for every live camera frame while translating. Frames that arrive
  /// while the previous one is still being analysed are simply dropped.
  void _onCameraFrame(CameraImage image) {
    if (!_isTranslating || _inFlight >= _maxInFlight || !_mlReady) return;
    _runInference(image);
  }

  Future<void> _runInference(CameraImage image) async {
    if (!_isCameraReady || _cameraController == null || !_mlReady) return;
    _inFlight++;

    try {
      String? result;
      try {
        // invokeMethod serialises the plane bytes immediately (before the
        // camera can reuse its buffers), so no extra copy is needed here.
        final planes = image.planes;
        result = await _landmarkChannel
            .invokeMethod<String>('detectLandmarksYuv', {
              'width': image.width,
              'height': image.height,
              'rotation': _cameraController!.description.sensorOrientation,
              'y': planes[0].bytes,
              'u': planes[1].bytes,
              'v': planes[2].bytes,
              'yRowStride': planes[0].bytesPerRow,
              'uvRowStride': planes[1].bytesPerRow,
              'uvPixelStride': planes[1].bytesPerPixel ?? 1,
            })
            .timeout(const Duration(seconds: 20));
      } on TimeoutException {
        if (mounted) setState(() => _statusMessage = 'Timeout — model still loading, try again');
        return;
      } on PlatformException catch (e) {
        if (mounted) {
          setState(() {
          _statusMessage = 'Detection error';
          _lastError = e.message ?? 'native crash (no message)';
        });
        }
        return;
      } catch (e) {
        if (mounted) {
          setState(() {
          _statusMessage = 'Detection error';
          _lastError = e.toString();
        });
        }
        return;
      }
      if (_selectedLanguage.isWords) {
        _wordFrame(result == null ? null : jsonDecode(result) as Map<String, dynamic>);
        return;
      }
      if (result == null) {
        // Hand left the frame — clear the vote window AND the last-committed
        // sign, so re-showing the same sign adds it again.
        _smoother.reset();
        _lastCommitted = '';
        if (mounted) {
          setState(() {
          _currentSign = '';
          _statusMessage = 'No hand detected — show your hand clearly';
        });
        }
        return;
      }
      if (mounted && _lastError.isNotEmpty) setState(() => _lastError = '');
      if (mounted) setState(() => _statusMessage = 'Hand found — running AI...');
      final json = jsonDecode(result) as Map<String, dynamic>;
      final rawList = json['landmarks'] as List<dynamic>;
      final landmarks = rawList.map((pt) {
        final m = pt as Map<String, dynamic>;
        return HandLandmark((m['x'] as num).toDouble(), (m['y'] as num).toDouble(), (m['z'] as num).toDouble());
      }).toList();

      final features = LandmarkProcessor.process(landmarks);
      if (features == null) {
        if (mounted) setState(() => _statusMessage = 'Hand detected — hold sign steady');
        return;
      }

      final prediction = await _inferenceService.predictAsync(features);

      // Feed this frame into the temporal majority-vote smoother. One frame is
      // NEVER trusted alone — a letter only surfaces once enough recent frames
      // agree. This mirrors the trained model's Python reference pipeline and
      // is what eliminates random misreads (e.g. a clean "D" flashing as "R").
      final smoothed = _smoother.update(
        label: prediction.isValid ? prediction.label : PredictionSmoother.uncertain,
        confidence: prediction.confidence,
        isHand: true,
      );

      if (mounted) {
        setState(() {
          final isMeaningful = smoothed.isStable &&
              smoothed.label != 'nothing' &&
              smoothed.label != PredictionSmoother.uncertain;
          if (isMeaningful) {
            _confidence = smoothed.confidence;
            // The character to commit (Urdu shows the actual glyph).
            String ch;
            if (_selectedLanguage == SignLanguage.psl) {
              ch = prediction.urduChar ?? smoothed.label;
            } else if (smoothed.label == 'space' || smoothed.label == 'del') {
              ch = ''; // handled by on-screen buttons
            } else {
              ch = smoothed.label; // A–Z / 0–9
            }
            _currentSign = ch;

            // ── AUTO-ADD: append automatically once a sign locks in ──────────
            // Guards: don't repeat the same held sign, and leave a short gap
            // between commits so finger transitions don't insert garbage.
            final now = DateTime.now();
            final isNew = ch.isNotEmpty &&
                (ch != _lastCommitted ||
                    now.difference(_lastCommitTime).inMilliseconds > 1400);
            if (isNew &&
                now.difference(_lastCommitTime).inMilliseconds > 500) {
              _translatedText += ch;
              _lastCommitted = ch;
              _lastCommitTime = now;
              _isSaved = false;
              _statusMessage = 'Added "$ch"';
              // Voice Guidance: read the sign aloud (Urdu letters use their
              // speakable class name, e.g. "Alif", since the TTS voice is EN).
              VoiceGuideService.instance.speak(
                  _selectedLanguage == SignLanguage.psl ? smoothed.label : ch,
                  interrupt: false);
            } else if (ch.isNotEmpty) {
              _statusMessage = 'Detected "$ch"';
            }
          } else {
            // Not locked in yet — short, calm status (no slow N/N counter).
            _statusMessage =
                _smoother.bufferFill > 0 ? 'Reading sign…' : 'Hold sign steady';
          }
        });
      }
    } catch (e) { debugPrint('Inference: $e'); }
    finally {
      _inFlight--;
    }
  }

  /// One processed camera frame in word mode ([json] null = no hand).
  void _wordFrame(Map<String, dynamic>? json) {
    final now = DateTime.now();
    final slots = <List<List<double>>?>[null, null];
    final w = (json?['w'] as num?)?.toDouble() ?? 0;
    final h = (json?['h'] as num?)?.toDouble() ?? 0;
    for (final hand in (json?['hands'] as List<dynamic>? ?? const [])) {
      final m = hand as Map<String, dynamic>;
      final pts = (m['points'] as List<dynamic>)
          .map((p) => _toDatasetFrame(
              (p as List<dynamic>).map((v) => (v as num).toDouble()).toList(),
              w,
              h))
          .toList();
      final slot = m['side'] == 'Left' ? 0 : 1;
      if (slots[slot] == null) {
        slots[slot] = pts;
      } else {
        slots[1 - slot] ??= pts;
      }
    }
    final hasHand = slots[0] != null || slots[1] != null;
    if (now.isBefore(_wordCooldownUntil)) return; // just added a word
    if (hasHand) {
      _clip.add(slots);
      _lastHandTime = now;
      _framesSinceTry++;
      if (_clip.length >= 8 && _framesSinceTry >= _wordPeekEvery && !_wordBusy) {
        _framesSinceTry = 0;
        _peekWord(List.of(_clip));
      }
    } else if (_clip.isNotEmpty) {
      _clip.add(slots);
    }
    final ended = _clip.isNotEmpty &&
        (now.difference(_lastHandTime).inMilliseconds > _wordEndGapMs ||
            _clip.length >= _wordMaxFrames);
    if (ended) {
      final clip = List.of(_clip);
      _resetWordClip();
      _classifyFinalWord(clip);
    } else if (_clip.isEmpty && mounted) {
      setState(() => _statusMessage = 'Show a word sign, then lower your hands');
    }
  }

  /// The word datasets were filmed in a different shape of frame than the
  /// phone's portrait preview (PSL: 16:9 landscape webcams, ASL: 3:4 portrait
  /// phones). MediaPipe's x/y are fractions of width/height, so the same hand
  /// looks squashed or stretched unless the points are placed into a virtual
  /// frame of the dataset's shape (same height or width, centred).
  List<double> _toDatasetFrame(List<double> p, double w, double h) {
    if (w <= 0 || h <= 0) return p;
    final target = _selectedLanguage == SignLanguage.pslWords ? 16 / 9 : 3 / 4;
    final phone = w / h;
    if (target > phone) {
      final vw = h * target; // wider virtual frame, same height
      return [(p[0] * w + (vw - w) / 2) / vw, p[1]];
    } else {
      final vh = w / target; // taller virtual frame, same width
      return [p[0], (p[1] * h + (vh - h) / 2) / vh];
    }
  }

  void _resetWordClip() {
    _clip.clear();
    _framesSinceTry = 0;
  }

  /// Best guesses for [clip], best first. The clip and its mirror image are
  /// both classified and averaged (left- and right-handed signing).
  Future<List<WordGuess>> _predictWord(List<List<List<List<double>>?>> clip) async {
    final lang = _selectedLanguage;
    final key = lang.code;
    List<List<List<List<double>>?>> mirror(List<List<List<List<double>>?>> c) => [
          for (final f in c)
            [
              for (final hand in f)
                hand == null ? null : [for (final pt in hand) [1 - pt[0], pt[1]]]
            ]
        ];
    final runs = await Future.wait([
      _inferenceService.predictWordAsync(
          WordFeatures.extract(clip, lang.wordHands), WordFeatures.seqLen),
      _inferenceService.predictWordAsync(
          WordFeatures.extract(mirror(clip), lang.wordHands), WordFeatures.seqLen),
    ]);
    if (!mounted || lang != _selectedLanguage) return const [];
    final score = <String, double>{};
    for (final run in runs) {
      for (final g in run) {
        score[g.label] = (score[g.label] ?? 0) + g.confidence / runs.length;
      }
    }
    final out = [
      for (final e in score.entries)
        if (WordLabels.isShown(key, e.key)) WordGuess(e.key, e.value)
    ]..sort((a, b) => b.confidence.compareTo(a.confidence));
    return out;
  }

  /// While signing: show what the model thinks so far (never added to text).
  Future<void> _peekWord(List<List<List<List<double>>?>> clip) async {
    _wordBusy = true;
    try {
      final top = await _predictWord(clip);
      if (top.isEmpty || _clip.isEmpty || !mounted) return;
      setState(() => _statusMessage =
          'Reading sign… maybe "${WordLabels.display(_selectedLanguage.code, top.first.label)}"');
    } finally {
      _wordBusy = false;
    }
  }

  /// Hands dropped (sign finished): classify the whole movement once.
  Future<void> _classifyFinalWord(List<List<List<List<double>>?>> clip) async {
    final handFrames = clip.where((f) => f[0] != null || f[1] != null).length;
    if (handFrames < 5) return;
    final top = await _predictWord(clip);
    if (top.isEmpty || !mounted) return;
    final g = top.first;
    if (g.confidence >= _wordMinConfidence) {
      _commitWord(g, top.skip(1).take(3).where((a) => a.confidence >= 0.05).toList());
    } else {
      setState(() {
        _wordAlternatives = top.take(3).toList();
        _lastWordText = '';
        _statusMessage = 'Not sure — tap the right word below, or sign again';
      });
    }
  }

  void _commitWord(WordGuess g, List<WordGuess> alternatives) {
    final word = WordLabels.display(_selectedLanguage.code, g.label);
    _resetWordClip();
    _wordCooldownUntil = DateTime.now().add(const Duration(milliseconds: 600));
    setState(() {
      _confidence = g.confidence;
      _currentSign = word;
      final sep = _translatedText.isEmpty || _translatedText.endsWith(' ') ? '' : ' ';
      _translatedText += '$sep$word';
      _lastWordText = word;
      _wordAlternatives = alternatives;
      _isSaved = false;
      _statusMessage = 'Added "$word"';
    });
    VoiceGuideService.instance.speak(WordLabels.english(g.label), interrupt: false);
  }

  /// User tapped an alternative: replace the last added word with it.
  void _pickAlternative(WordGuess g) {
    final word = WordLabels.display(_selectedLanguage.code, g.label);
    setState(() {
      if (_lastWordText.isNotEmpty && _translatedText.endsWith(_lastWordText)) {
        _translatedText =
            _translatedText.substring(0, _translatedText.length - _lastWordText.length);
      }
      final sep = _translatedText.isEmpty || _translatedText.endsWith(' ') ? '' : ' ';
      _translatedText += '$sep$word';
      _currentSign = word;
      _confidence = g.confidence;
      _lastWordText = word;
      _wordAlternatives = const [];
      _isSaved = false;
      _statusMessage = 'Changed to "$word"';
    });
    VoiceGuideService.instance.speak(WordLabels.english(g.label), interrupt: false);
  }

  Future<void> _switchLanguage(SignLanguage lang) async {
    if (lang == _selectedLanguage) return;
    if (_unavailable.contains(lang)) {
      CustomErrorUI.showSnackBar(
        context,
        '${_languageName(lang)} recognition is coming soon.',
        isError: false,
      );
      return;
    }
    _stopTranslation();
    _smoother.reset();
    _resetWordClip(); _wordAlternatives = const []; _lastWordText = '';
    setState(() { _selectedLanguage = lang; _mlReady = false; _modelMissing = false; _translatedText = ''; });
    await _loadModel();
  }

  @override
  void dispose() {
    _stopFrameStream();
    _cameraController?.dispose();
    _outputController.dispose();
    _inferenceService.dispose();
    _tts.stop();
    _cloudTts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: _buildAppBar(isDark),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(children: [
          _buildLanguageSwitcher(), const SizedBox(height: 12),
          _buildCameraView(), const SizedBox(height: 10),
          _buildCurrentSignBadge(), const SizedBox(height: 10),
          if (_lastError.isNotEmpty) ...[_buildErrorPanel(), const SizedBox(height: 10)],
          if (_isTranslating) ...[_buildCaptureControls(isDark), const SizedBox(height: 14)],
          _buildScanControls(), const SizedBox(height: 20),
          _buildTranslationOutputCard(isDark),
          const SizedBox(height: 120),
        ]),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool isDark) {
    final ic = isDark ? Colors.white : AppColors.darkBlue;
    return AppBar(
      backgroundColor: Colors.transparent, scrolledUnderElevation: 0,
      elevation: 0, centerTitle: true,
      title: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: isDark ? const Color(0xFF1C2629) : AppColors.iconBg, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: _mlReady ? AppColors.success : (_modelMissing ? AppColors.error : Colors.orange), shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(_mlReady ? 'AI Engine Ready' : (_modelMissing ? 'Model Not Available' : 'Loading Model...'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _mlReady ? AppColors.primary : (_modelMissing ? AppColors.error : Colors.orange), fontFamily: 'Poppins')),
        ]),
      ),
      leading: Navigator.canPop(context)
          ? IconButton(icon: Icon(Icons.arrow_back_ios_new_rounded, color: ic, size: 20), onPressed: () => Navigator.pop(context))
          : null,
    );
  }

  Widget _buildLanguageSwitcher() => Column(children: [
    Row(children: [
      _langChip(label: 'English', lang: SignLanguage.asl), const SizedBox(width: 8),
      _langChip(label: 'Numbers', lang: SignLanguage.numbers), const SizedBox(width: 8),
      _langChip(label: 'Urdu', lang: SignLanguage.psl),
    ]),
    const SizedBox(height: 8),
    Row(children: [
      _langChip(label: 'ASL Words', lang: SignLanguage.aslWords), const SizedBox(width: 8),
      _langChip(label: 'PSL Words', lang: SignLanguage.pslWords),
    ]),
  ]);

  Widget _langChip({required String label, required SignLanguage lang}) {
    final active = _selectedLanguage == lang;
    final soon = _unavailable.contains(lang);
    return Expanded(child: GestureDetector(onTap: () => _switchLanguage(lang),
      child: AnimatedContainer(duration: const Duration(milliseconds: 200), padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: active ? AppColors.primary.withValues(alpha: 0.12) : Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? AppColors.primary : Colors.grey.shade200, width: active ? 1.5 : 1)),
        child: Opacity(
          opacity: soon ? 0.55 : 1,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: active ? AppColors.primary : AppColors.textLight, fontFamily: 'Poppins')),
            if (soon) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(6)),
                child: const Text('Soon', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.orange, fontFamily: 'Poppins')),
              ),
            ],
          ]),
        ))));
  }

  Widget _buildErrorPanel() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.error.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Icon(Icons.bug_report_rounded, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          const Expanded(child: Text('Full error (tap to copy)',
              style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold, fontSize: 13, fontFamily: 'Poppins'))),
          GestureDetector(
            onTap: () { Clipboard.setData(ClipboardData(text: _lastError)); CustomErrorUI.showSnackBar(context, 'Error copied', isError: false); },
            child: const Icon(Icons.copy_rounded, color: AppColors.error, size: 16),
          ),
        ]),
        const SizedBox(height: 8),
        SelectableText(_lastError,
            style: const TextStyle(color: AppColors.error, fontSize: 12, fontFamily: 'monospace', height: 1.4)),
      ],
    ));

  Widget _buildCurrentSignBadge() {
    final alts = _selectedLanguage.isWords ? _wordAlternatives : const <WordGuess>[];
    if (_currentSign.isEmpty && alts.isEmpty) return const SizedBox.shrink();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (_currentSign.isNotEmpty) _signBadge(),
      if (alts.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(_lastWordText.isEmpty ? 'Which word was it?' : 'Wrong word? Tap the right one:',
            style: const TextStyle(fontSize: 12, color: AppColors.textLight, fontFamily: 'Poppins')),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
          for (final a in alts)
            ActionChip(
              label: Text(WordLabels.display(_selectedLanguage.code, a.label)),
              avatar: const Icon(Icons.swap_horiz_rounded, size: 18),
              onPressed: () => _pickAlternative(a),
              backgroundColor: Colors.white.withValues(alpha: 0.7),
              side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
        ]),
      ],
    ]);
  }

  Widget _signBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF3DB5A6), Color(0xFF23867A)]), borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))]),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(_currentSign.toUpperCase(), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white, fontFamily: 'Poppins', letterSpacing: 2)),
        const SizedBox(width: 12),
        Text('${(_confidence * 100).toInt()}%', style: TextStyle(fontSize: 14, color: Colors.white.withValues(alpha: 0.8), fontFamily: 'Poppins')),
      ]));
  }

  // ── Manual capture controls — user commits each letter, so accidental
  //    signs during hand movement never enter the word. ──────────────────────

  void _addSpace() => setState(() { _translatedText += ' '; _isSaved = false; });
  void _backspace() {
    if (_translatedText.isEmpty) return;
    setState(() {
      _translatedText = _translatedText.substring(0, _translatedText.length - 1);
      _isSaved = false;
    });
  }

  Future<void> _saveToHistory() async {
    final text = _translatedText.trim();
    if (text.isEmpty) {
      CustomErrorUI.showSnackBar(context, 'Nothing to save yet');
      return;
    }
    if (_isSaved) {
      _showAlreadySavedDialog();
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      CustomErrorUI.showSnackBar(context, 'Please sign in to save history');
      return;
    }
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('history')
          .add({
        'text': text,
        'language': _languageName(_selectedLanguage),
        'confidence': (_confidence * 100).round(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        setState(() => _isSaved = true);
        CustomErrorUI.showSnackBar(context, 'Saved to History!', isError: false);
      }
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, 'Could not save: $e');
    }
  }

  void _showAlreadySavedDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1C2629) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_circle_rounded,
                color: AppColors.success, size: 22),
          ),
          const SizedBox(width: 12),
          Text(
            'Already Saved',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: isDark ? Colors.white : const Color(0xFF161F22),
            ),
          ),
        ]),
        content: Text(
          'This translation has already been saved to your history. Keep signing to add more!',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 13,
            height: 1.5,
            color: isDark ? Colors.white70 : AppColors.textLight,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Got it',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCaptureControls(bool isDark) {
    // Signs are added AUTOMATICALLY when they lock in — no manual "Add".
    // The Space / Delete / Clear helpers remain.
    return Column(
      children: [
        // Helpers: Space · Delete · Clear
        Row(
          children: [
            Expanded(child: _miniControl(isDark, Icons.space_bar_rounded, 'Space', _addSpace)),
            const SizedBox(width: 10),
            Expanded(child: _miniControl(isDark, Icons.backspace_outlined, 'Delete', _backspace)),
            const SizedBox(width: 10),
            Expanded(child: _miniControl(isDark, Icons.clear_all_rounded, 'Clear',
                () => setState(() => _translatedText = ''))),
          ],
        ),
      ],
    );
  }

  Widget _miniControl(bool isDark, IconData icon, String label, VoidCallback onTap) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: isDark ? Colors.white70 : AppColors.darkBlue,
        side: BorderSide(color: isDark ? Colors.white24 : Colors.grey.shade300),
        padding: const EdgeInsets.symmetric(vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Poppins')),
        ],
      ),
    );
  }

  Widget _buildCameraView() {
    final h = MediaQuery.of(context).size.height;
    return Container(
      // Larger preview → more pixels on the hand → clearer landmarks and more
      // accurate sign detection.
      width: double.infinity, height: h * 0.48,
      decoration: BoxDecoration(color: AppColors.midnight, borderRadius: BorderRadius.circular(28),
          boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.12), blurRadius: 25, offset: const Offset(0, 10))],
          border: Border.all(color: _isTranslating ? AppColors.accent.withValues(alpha: 0.6) : AppColors.accent.withValues(alpha: 0.2), width: _isTranslating ? 2 : 1.5)),
      child: ClipRRect(borderRadius: BorderRadius.circular(28), child: Stack(fit: StackFit.expand, children: [
        if (_permissionGranted && _isCameraReady && _cameraController != null && _cameraController!.value.isInitialized)
          FittedBox(fit: BoxFit.cover, child: SizedBox(width: _cameraController!.value.previewSize?.height ?? 1, height: _cameraController!.value.previewSize?.width ?? 1, child: CameraPreview(_cameraController!)))
        else Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.videocam_off_outlined, size: 48, color: Colors.white.withValues(alpha: 0.5)), const SizedBox(height: 12),
          Text(_permissionGranted ? 'Initializing...' : 'Camera Access Required', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 14, fontFamily: 'Poppins')),
          if (!_permissionGranted) ...[const SizedBox(height: 16),
            ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.darkBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: _requestCameraPermission, child: const Text('Grant Permission', style: TextStyle(fontWeight: FontWeight.bold)))],
        ]),
        if (_isCameraReady && _isTranslating)
          Center(child: TweenAnimationBuilder<double>(tween: Tween(begin: 0.0, end: 1.0), duration: const Duration(seconds: 2),
            builder: (ctx, v, _) => SizedBox(width: 200, height: 200, child: Stack(children: [
              Positioned(top: 200 * ((v * 2) % 1.0), left: 0, right: 0, child: Container(height: 2, decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [AppColors.success.withValues(alpha: 0), AppColors.success, AppColors.success.withValues(alpha: 0)]),
                  boxShadow: [BoxShadow(color: AppColors.success.withValues(alpha: 0.5), blurRadius: 8, spreadRadius: 2)]))),
              _corner(top: 0, left: 0, rotation: 0), _corner(top: 0, right: 0, rotation: 1.57),
              _corner(bottom: 0, left: 0, rotation: 4.71), _corner(bottom: 0, right: 0, rotation: 3.14),
            ])))),
        if (_isCameraReady) Positioned(top: 16, right: 16, child: Container(
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: 0.1))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(icon: Icon(_isFlashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded, color: _isFlashOn ? Colors.amber : Colors.white, size: 18), onPressed: _toggleFlash),
            IconButton(icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white, size: 18), onPressed: _toggleCamera),
          ]))),
        if (_isCameraReady && _isTranslating) Positioned(bottom: 10, left: 12, right: 12, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            const Icon(Icons.radar_rounded, color: AppColors.success, size: 11), const SizedBox(width: 6),
            Expanded(child: Text(_statusMessage.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.2, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis)),
          ]))),
      ])));
  }

  Widget _corner({double? top, double? bottom, double? left, double? right, required double rotation}) =>
    Positioned(top: top, bottom: bottom, left: left, right: right, child: Transform.rotate(angle: rotation,
      child: Container(width: 26, height: 26, decoration: BoxDecoration(border: Border(
        top: BorderSide(color: AppColors.success.withValues(alpha: 0.8), width: 3),
        left: BorderSide(color: AppColors.success.withValues(alpha: 0.8), width: 3))))));

  Widget _buildScanControls() => AnimatedContainer(
    duration: const Duration(milliseconds: 300), width: double.infinity,
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(colors: _isTranslating ? [AppColors.error, const Color(0xFFD9383A)] : [Color(0xFF3DB5A6), Color(0xFF23867A)]),
        boxShadow: [BoxShadow(color: (_isTranslating ? AppColors.error : AppColors.primary).withValues(alpha: 0.3), blurRadius: 15, offset: const Offset(0, 6))]),
    child: Material(color: Colors.transparent, borderRadius: BorderRadius.circular(20), clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (!_mlReady) { CustomErrorUI.showSnackBar(context, 'Model loading, please wait...'); return; }
          if (_isTranslating) { _stopTranslation(); } else { _startTranslation(); }
        },
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 18),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(_isTranslating ? Icons.stop_circle_rounded : Icons.auto_awesome_rounded, color: Colors.white, size: 24), const SizedBox(width: 10),
            Text(_isTranslating ? 'Stop Translation' : 'Start Real-Time Translation',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.5, fontFamily: 'Poppins')),
          ])))));

  // Unified output card: shows the signed text in an EDITABLE box (read it,
  // edit it, or type your own), with a prominent Speak button so any text —
  // signed or typed — can be spoken aloud. Replaces the old separate
  // "Text to Speech" tab entirely.
  Widget _buildTranslationOutputCard(bool isDark) {
    final hasText = _translatedText.trim().isNotEmpty;
    final innerBg = isDark ? const Color(0xFF121A1C) : AppColors.background;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: glassFill(isDark),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04), blurRadius: 20, offset: const Offset(0, 8))],
        border: Border.all(color: isDark ? Colors.white12 : AppColors.background, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── Header ──
        Row(children: [
          Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: AppColors.iconBg, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.translate_rounded, color: AppColors.primary, size: 18)),
          const SizedBox(width: 10),
          Text('Translation', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: isDark ? Colors.white : AppColors.darkBlue, fontFamily: 'Poppins')),
          const Spacer(),
          if (hasText) ...[
            IconButton(
                icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.textLight),
                tooltip: 'Copy',
                onPressed: () { Clipboard.setData(ClipboardData(text: _translatedText)); CustomErrorUI.showSnackBar(context, 'Copied!', isError: false); },
                constraints: const BoxConstraints(), padding: const EdgeInsets.all(6)),
            const SizedBox(width: 4),
            IconButton(
                icon: const Icon(Icons.clear_rounded, size: 18, color: AppColors.textLight),
                tooltip: 'Clear',
                onPressed: () => setState(() { _translatedText = ''; _isSaved = false; }),
                constraints: const BoxConstraints(), padding: const EdgeInsets.all(6)),
          ],
        ]),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: Color(0xFFEAF3F4))),

        // ── Editable output box — signs auto-fill here; user can also type ──
        Container(
          decoration: BoxDecoration(
            color: innerBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE1ECEE)),
          ),
          child: TextField(
            controller: _outputController,
            minLines: 2,
            maxLines: 6,
            textAlignVertical: TextAlignVertical.top,
            keyboardType: TextInputType.multiline,
            scrollPhysics: const BouncingScrollPhysics(),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: isDark ? Colors.white : AppColors.textDark, height: 1.4, fontFamily: 'Poppins', letterSpacing: 1),
            cursorColor: AppColors.primary,
            decoration: InputDecoration(
              hintText: 'Sign to build text — or type here — then tap Speak',
              hintStyle: TextStyle(color: isDark ? Colors.white38 : AppColors.textLight.withValues(alpha: 0.7), fontSize: 14, fontWeight: FontWeight.w500, fontFamily: 'Poppins', letterSpacing: 0),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
            onChanged: (_) => setState(() => _isSaved = false),
          ),
        ),

        // ── Confidence + active model ──
        if (_confidence > 0) ...[
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              const Icon(Icons.check_circle_outline_rounded, size: 13, color: AppColors.success), const SizedBox(width: 4),
              Text('Confidence: ${(_confidence * 100).toInt()}%', style: const TextStyle(color: AppColors.success, fontSize: 11, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
            ]),
            Text(
                '${_languageName(_selectedLanguage)} Model',
                style: TextStyle(color: AppColors.textLight.withValues(alpha: 0.7), fontSize: 11, fontFamily: 'Poppins')),
          ]),
        ],

        const SizedBox(height: 14),
        // ── Speed selector ────────────────────────────────────────────────────
        Row(children: [
          Text('Speed:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: isDark ? Colors.white60 : AppColors.textLight)),
          const SizedBox(width: 8),
          for (final option in [('Slow', 0.38), ('Normal', 0.52), ('Fast', 0.75)]) ...[
            GestureDetector(
              onTap: () => setState(() => _speechRate = option.$2),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: _speechRate == option.$2
                      ? AppColors.primary
                      : (isDark ? Colors.white10 : const Color(0xFFE3EEF0)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  option.$1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Poppins',
                    color: _speechRate == option.$2 ? Colors.white : (isDark ? Colors.white70 : AppColors.primary),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ]),
        const SizedBox(height: 12),
        // ── Actions: Speak/Pause/Resume + Stop + Save ─────────────────────────
        Row(children: [
          // Primary action button: Speak → Pause (when playing) → Resume (when paused)
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isPaused
                    ? const Color(0xFF059669)   // green = resume
                    : _isSpeaking
                        ? const Color(0xFFF59E0B) // amber = pause
                        : AppColors.primary,      // blue = speak
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 3,
              ),
              icon: Icon(
                _isPaused ? Icons.play_arrow_rounded
                    : _isSpeaking ? Icons.pause_rounded
                        : Icons.volume_up_rounded,
                size: 20,
              ),
              label: Text(
                _isPaused ? 'Resume' : _isSpeaking ? 'Pause' : 'Speak',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: 'Poppins'),
              ),
              onPressed: _speakText,
            ),
          ),
          // Stop button — visible only when speaking or paused
          if (_isSpeaking || _isPaused) ...[
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 3,
              ),
              onPressed: _stopSpeech,
              child: const Icon(Icons.stop_rounded, size: 20),
            ),
          ],
          const SizedBox(width: 8),
          Expanded(
            flex: 1,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _isSaved ? AppColors.success : AppColors.primary,
                side: BorderSide(color: (_isSaved ? AppColors.success : AppColors.primary).withValues(alpha: 0.5)),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: Icon(_isSaved ? Icons.check_circle_rounded : Icons.save_rounded, size: 18),
              label: Text(_isSaved ? 'Saved' : 'Save',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFamily: 'Poppins')),
              onPressed: _saveToHistory,
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Icon(Icons.info_outline_rounded, size: 13, color: AppColors.textLight.withValues(alpha: 0.7)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Speaks aloud — auto-detects English & Urdu, works offline too.',
              style: TextStyle(color: AppColors.textLight.withValues(alpha: 0.8), fontSize: 11, fontFamily: 'Poppins'),
            ),
          ),
        ]),
      ]),
    );
  }
}
