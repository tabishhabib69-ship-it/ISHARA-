import '../services/camera_guidance.dart';
import '../widgets/camera_guidance_overlay.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart' hide Text;
import '../l10n/text.dart';
import '../l10n/app_lang.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';

import 'package:permission_handler/permission_handler.dart';
import '../theme/app_colors.dart';

import '../widgets/custom_error_ui.dart';
import '../widgets/translate_widgets.dart';
import '../widgets/translation_output_card.dart';
import '../core/repositories/history_repository.dart';
import '../services/speech_controller.dart';
import '../services/translate_language.dart';
import '../widgets/whatsapp_send_sheet.dart';
import '../messaging/screens/select_recipient_screen.dart';
import '../services/sentence_service.dart';
import 'ai_sign_screen.dart';
import '../services/word_recognizer.dart';
import '../services/tflite_service.dart';
import '../services/landmark_processor.dart';
import '../services/prediction_smoother.dart';


import '../services/word_labels.dart';

class CameraTranslateScreen extends StatefulWidget {
  /// When true (opened from Conversation mode) the screen shows a
  /// "Send to chat" button that returns the detected text to the caller.
  final bool pickMode;
  const CameraTranslateScreen({super.key, this.pickMode = false});
  @override
  State<CameraTranslateScreen> createState() => _CameraTranslateScreenState();
}

class _CameraTranslateScreenState extends State<CameraTranslateScreen> {
  final CameraGuidanceController _guidance = CameraGuidanceController();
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
  // Roman label -> Urdu letter, learned from valid frames. The vote winner is
  // looked up here so the text never gets a Roman name or another frame's letter.
  final Map<String, String> _urduByLabel = {};
  DateTime _lastCommitTime = DateTime.fromMillisecondsSinceEpoch(0);
  double _confidence = 0.0;
  bool _isSaved = false;
  String _statusMessage = 'Position hand in camera view';
  String _lastError = '';

  final SignoraInferenceService _inferenceService = SignoraInferenceService();
  // Temporal majority-vote smoother — balanced window (3 of the last 4): fast
  // enough for real-time auto-add, but accurate enough to reject misreads.
  // Urdu has 37 look-alike letters, so it needs stronger agreement (5 of the
  // last 6 frames, each >= 80% sure) before a letter locks in. This is what
  // stops random letters being added while the hand moves between signs.
  static PredictionSmoother _smootherFor(SignLanguage l) =>
      l == SignLanguage.psl
          ? PredictionSmoother(bufferSize: 6, minVoteCount: 5, confThreshold: 0.80)
          : PredictionSmoother(bufferSize: 4, minVoteCount: 3);
  late PredictionSmoother _smoother = _smootherFor(_selectedLanguage);
  SignLanguage _selectedLanguage = SignLanguage.asl;
  bool _mlReady = false;
  bool _modelMissing = false; // the selected language's .tflite isn't installed
  // Languages whose model isn't installed — their chips show "Soon".
  final Set<SignLanguage> _unavailable = {};

  // ── Word mode (dynamic signs): recognition logic is in WordRecognizer ────
  late final WordRecognizer _words = WordRecognizer(
    inference: _inferenceService,
    language: _selectedLanguage,
    onStatus: _onWordStatus,
    onCommit: _onWordCommit,
    onUncertain: _onWordUncertain,
  );
  // Other likely words for the last added word; tap one to swap it in.
  List<WordGuess> _wordAlternatives = const [];
  String _lastWordText = '';

  static String _languageName(SignLanguage l) => switch (l) {
        SignLanguage.asl => 'English',
        SignLanguage.numbers => 'Numbers',
        SignLanguage.psl => 'Urdu',
        SignLanguage.aslWords => 'ASL Words',
        SignLanguage.pslWords => 'PSL Words',
        SignLanguage.gestures => 'Gestures',
      };

  Future<void> _checkAvailableModels() async {
    for (final lang in SignLanguage.values) {
      final ok = await _inferenceService.isModelAvailable(lang);
      if (!ok) _unavailable.add(lang);
    }
    if (mounted) setState(() {});
  }

  // ── Text-to-Speech + history (logic lives in their own classes) ─────────
  late final SpeechController _speech = SpeechController(
    onMessage: (msg, {bool isError = true}) {
      if (mounted) CustomErrorUI.showSnackBar(context, msg, isError: isError);
    },
  );
  final HistoryRepository _history = HistoryRepository();

  // ── Make sentence (words → proper sentence) ──────────────────────────────
  final SentenceService _sentences = SentenceService();
  bool _sentenceBusy = false;
  // Sentence mode: when the user stops a word-signing session, turn the words
  // into a sentence automatically and offer to send it on WhatsApp.
  bool _autoSentence = true;
  String? _beforeSentence; // text before the last "Make sentence", for Undo

  @override
  void initState() {
    super.initState();
    // Start in whichever language was picked on the Home screen.
    _selectedLanguage = selectedSignLanguage.value;
    _smoother = _smootherFor(_selectedLanguage);
    selectedSignLanguage.addListener(_onHomeLanguageChanged);
    _requestCameraPermission();
    _loadModel();
    _checkAvailableModels();
    _speech.init();
  }

  void _onHomeLanguageChanged() => _switchLanguage(selectedSignLanguage.value);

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

  void _stopTranslation({bool autoSentence = false}) {
    _stopFrameStream();
    _smoother.reset();
    _words.reset(); _wordAlternatives = const []; _lastWordText = '';
    _guidance.reset();
    _lastCommitted = '';
    if (_isTranslating && _translatedText.trim().isNotEmpty) {
      // Auto-save the session to History so it isn't lost if Save is forgotten.
      if (!_isSaved && _history.isSignedIn) _saveToHistory();
    }
    setState(() { _isTranslating = false; _currentSign = ''; _statusMessage = 'Position hand in camera view'; });
    if (autoSentence && _autoSentence && _selectedLanguage.isWords &&
        _translatedText.trim().isNotEmpty) {
      _makeSentence(offerSend: true);
    }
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
      _guidance.onResult(result);
      if (_selectedLanguage.isWords) {
        _words.frame(result == null ? null : jsonDecode(result) as Map<String, dynamic>);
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
      if (prediction.isValid && prediction.urduChar != null) {
        _urduByLabel[prediction.label] = prediction.urduChar!;
      }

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
              ch = _urduByLabel[smoothed.label] ?? ''; // Urdu glyph only, never the Roman name
            } else if (_selectedLanguage == SignLanguage.gestures) {
              // A whole word ("Victory"), added with a space before it.
              final w = WordLabels.display('gest', smoothed.label);
              ch = _translatedText.isEmpty || _translatedText.endsWith(' ') ? w : ' $w';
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

  /// A word was recognised by [WordRecognizer]: append it to the text.
  void _onWordCommit(WordGuess g, List<WordGuess> alternatives) {
    if (!mounted) return;
    final word = WordLabels.display(_selectedLanguage.code, g.label);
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
  }

  /// Clip classified but too uncertain: let the user pick from the top guesses.
  void _onWordUncertain(List<WordGuess> top) {
    if (!mounted) return;
    setState(() {
      _wordAlternatives = top;
      _lastWordText = '';
      _statusMessage = 'Not sure — tap the right word below, or sign again';
    });
  }

  void _onWordStatus(String status) {
    if (mounted) setState(() => _statusMessage = status);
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
    _words.reset(); _wordAlternatives = const []; _lastWordText = '';
    setState(() { _selectedLanguage = lang; _words.language = lang; _smoother = _smootherFor(lang); _mlReady = false; _modelMissing = false; _translatedText = ''; });
    // Keep Home's toggle in sync (after the state is updated, so the listener
    // sees the same language and does nothing).
    selectedSignLanguage.value = lang;
    await _loadModel();
  }

  @override
  void dispose() {
    selectedSignLanguage.removeListener(_onHomeLanguageChanged);
    _stopFrameStream();
    _cameraController?.dispose();
    _outputController.dispose();
    _inferenceService.dispose();
    _guidance.dispose();
    _words.dispose();
    _speech.dispose();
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
          if (_lastError.isNotEmpty) ...[TranslateErrorPanel(error: _lastError), const SizedBox(height: 10)],
          if (_isTranslating) ...[_buildCaptureControls(isDark), const SizedBox(height: 14)],
          _buildScanControls(),
          const SizedBox(height: 10),
          _buildAiSignButton(),
          if (_selectedLanguage.isWords) _buildAutoSentenceToggle(),
          const SizedBox(height: 20),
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
        decoration: BoxDecoration(color: isDark ? const Color(0xFF293044) : AppColors.iconBg, borderRadius: BorderRadius.circular(14)),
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
      _langChip(label: 'PSL Words', lang: SignLanguage.pslWords), const SizedBox(width: 8),
      _langChip(label: 'Gestures', lang: SignLanguage.gestures),
    ]),
  ]);

  Widget _langChip({required String label, required SignLanguage lang}) {
    final active = _selectedLanguage == lang;
    final soon = _unavailable.contains(lang);
    return Expanded(child: GestureDetector(onTap: () => _switchLanguage(lang),
      child: AnimatedContainer(duration: const Duration(milliseconds: 200), padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: active ? AppColors.primary : const Color(0xFF141B2E), borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? AppColors.primary : Colors.white.withValues(alpha: 0.12), width: active ? 1.5 : 1)),
        child: Opacity(
          opacity: soon ? 0.55 : 1,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: active ? Colors.white : const Color(0xFFC9CFE6), fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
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

  Widget _buildCurrentSignBadge() {
    final alts = _selectedLanguage.isWords ? _wordAlternatives : const <WordGuess>[];
    if (_currentSign.isEmpty && alts.isEmpty) return const SizedBox.shrink();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (_currentSign.isNotEmpty) _signBadge(),
      if (alts.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(_lastWordText.isEmpty ? 'Which word was it?' : 'Wrong word? Tap the right one:',
            style: TextStyle(fontSize: 12, color: AppColors.textLight, fontFamily: 'Poppins')),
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
      decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF7567F8), Color(0xFF5646D8)]), borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))]),
      child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(_currentSign.toUpperCase(), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Colors.white, fontFamily: 'Poppins', letterSpacing: 2)),
        const SizedBox(width: 12),
        Text('${(_confidence * 100).toInt()}%', style: TextStyle(fontSize: 14, color: Colors.white.withValues(alpha: 0.8), fontFamily: 'Poppins')),
      ])));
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

  Future<void> _makeSentence({bool offerSend = false}) async {
    final text = _translatedText.trim();
    if (text.isEmpty) {
      CustomErrorUI.showSnackBar(context, 'Nothing to turn into a sentence yet — sign some words first');
      return;
    }
    setState(() => _sentenceBusy = true);
    final result = await _sentences.build(text);
    if (!mounted) return;
    setState(() {
      _sentenceBusy = false;
      if (result.text.isNotEmpty) {
        _beforeSentence = _translatedText;
        _translatedText = result.text;
        _isSaved = false;
      }
    });
    if (offerSend && result.text.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(result.usedAi
              ? 'Sentence ready'
              : result.aiNotEnabled
                  ? 'AI is not enabled for this project yet — basic sentence made. Check it first'
                  : 'Basic sentence made (AI unavailable) — check it first'),
          action: SnackBarAction(
            label: 'WhatsApp',
            onPressed: () => showWhatsAppSendSheet(context, _translatedText.trim()),
          ),
        ));
    } else if (!result.usedAi) {
      CustomErrorUI.showSnackBar(
          context,
          result.aiNotEnabled
              ? 'AI is not enabled for this project yet (Firebase AI Logic) — made a basic sentence. Check it before sending.'
              : 'Offline / AI unavailable — made a basic sentence. Check it before sending.',
          isError: false);
    }
  }

  void _undoSentence() {
    final before = _beforeSentence;
    if (before == null) return;
    setState(() {
      _translatedText = before;
      _beforeSentence = null;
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
      showAlreadySavedDialog(context);
      return;
    }
    if (!_history.isSignedIn) {
      CustomErrorUI.showSnackBar(context, 'Please sign in to save history');
      return;
    }
    try {
      await _history.saveTranslation(
        text: text,
        language: _languageName(_selectedLanguage),
        confidence: _confidence,
      );
      if (mounted) {
        setState(() => _isSaved = true);
        CustomErrorUI.showSnackBar(context, 'Saved to History!', isError: false);
      }
    } catch (e) {
      if (mounted) CustomErrorUI.showSnackBar(context, 'Could not save: $e');
    }
  }

  Widget _buildCaptureControls(bool isDark) {
    // Signs are added AUTOMATICALLY when they lock in — no manual "Add".
    // The Space / Delete / Clear helpers remain.
    return Column(
      children: [
        // Helpers: Space · Delete · Clear
        Row(
          children: [
            Expanded(child: TranslateMiniControl(isDark: isDark, icon: Icons.space_bar_rounded, label: 'Space', onTap: _addSpace)),
            const SizedBox(width: 10),
            Expanded(child: TranslateMiniControl(isDark: isDark, icon: Icons.backspace_outlined, label: 'Delete', onTap: _backspace)),
            const SizedBox(width: 10),
            Expanded(child: TranslateMiniControl(isDark: isDark, icon: Icons.clear_all_rounded, label: 'Clear', onTap: () => setState(() => _translatedText = ''))),
          ],
        ),
      ],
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
        if (_isCameraReady && _isTranslating) Positioned(top: 16, left: 16, right: 110, child: Align(alignment: Alignment.centerLeft, child: CameraGuidanceOverlay(controller: _guidance))),
        if (_isCameraReady && _isTranslating) Positioned(bottom: 10, left: 12, right: 12, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            const Icon(Icons.radar_rounded, color: AppColors.success, size: 11), const SizedBox(width: 6),
            Expanded(child: Text(isUrdu ? tl(_statusMessage) : _statusMessage.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.2, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis)),
          ]))),
      ])));
  }

  Widget _corner({double? top, double? bottom, double? left, double? right, required double rotation}) =>
    Positioned(top: top, bottom: bottom, left: left, right: right, child: Transform.rotate(angle: rotation,
      child: Container(width: 26, height: 26, decoration: BoxDecoration(border: Border(
        top: BorderSide(color: AppColors.success.withValues(alpha: 0.8), width: 3),
        left: BorderSide(color: AppColors.success.withValues(alpha: 0.8), width: 3))))));

  Future<void> _openAiSign() async {
    if (_isTranslating) _stopTranslation();
    await _stopFrameStream();
    // Free the camera so the AI Sign screen can open it.
    final old = _cameraController;
    _cameraController = null;
    setState(() => _isCameraReady = false);
    await old?.dispose();
    if (!mounted) return;
    final psl = _selectedLanguage == SignLanguage.psl || _selectedLanguage == SignLanguage.pslWords;
    final text = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => AiSignScreen(psl: psl)));
    if (!mounted) return;
    if (_cameras.isNotEmpty) await _setupCameraController(_cameras[_selectedCameraIndex]);
    if (text != null && text.trim().isNotEmpty && mounted) {
      setState(() {
        final cur = _translatedText;
        _translatedText = cur.isEmpty || cur.endsWith(' ') ? '$cur$text' : '$cur $text';
        _isSaved = false;
      });
    }
  }

  Widget _buildAiSignButton() => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _openAiSign,
          icon: const Icon(Icons.psychology_alt_rounded),
          label: Flexible(
              child: Text('AI Sign (beta): unknown signs',
                  overflow: TextOverflow.ellipsis, maxLines: 1)),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            foregroundColor: AppColors.primary,
            side: BorderSide(color: AppColors.primary.withValues(alpha: 0.5)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
        ),
      );

  Widget _buildAutoSentenceToggle() => SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        dense: true,
        activeColor: AppColors.primary,
        title: Text('Make a sentence when I stop',
            style: TextStyle(fontSize: 13, color: AppColors.textMedium, fontFamily: 'Poppins')),
        subtitle: Text('Sign words with a short pause between them',
            style: TextStyle(fontSize: 11, color: AppColors.textLight, fontFamily: 'Poppins')),
        value: _autoSentence,
        onChanged: (v) => setState(() => _autoSentence = v),
      );

  Widget _buildScanControls() => AnimatedContainer(
    duration: const Duration(milliseconds: 300), width: double.infinity,
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(colors: _isTranslating ? [AppColors.error, const Color(0xFFD9383A)] : [Color(0xFF7567F8), Color(0xFF5646D8)]),
        boxShadow: [BoxShadow(color: (_isTranslating ? AppColors.error : AppColors.primary).withValues(alpha: 0.3), blurRadius: 15, offset: const Offset(0, 6))]),
    child: Material(color: Colors.transparent, borderRadius: BorderRadius.circular(20), clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (!_mlReady) { CustomErrorUI.showSnackBar(context, 'Model loading, please wait...'); return; }
          if (_isTranslating) { _stopTranslation(autoSentence: true); } else { _startTranslation(); }
        },
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 18),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(_isTranslating ? Icons.stop_circle_rounded : Icons.auto_awesome_rounded, color: Colors.white, size: 24), const SizedBox(width: 10),
            Flexible(child: Text(_isTranslating ? 'Stop Translation' : 'Start Real-Time Translation',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 0.5, fontFamily: 'Poppins'), overflow: TextOverflow.ellipsis, maxLines: 2)),
          ])))));

  Widget _buildTranslationOutputCard(bool isDark) => TranslationOutputCard(
        isDark: isDark,
        controller: _outputController,
        speech: _speech,
        confidence: _confidence,
        languageName: _languageName(_selectedLanguage),
        isSaved: _isSaved,
        pickMode: widget.pickMode,
        onChanged: () => setState(() => _isSaved = false),
        onCopy: () {
          Clipboard.setData(ClipboardData(text: _translatedText));
          CustomErrorUI.showSnackBar(context, 'Copied!', isError: false);
        },
        onClear: () => setState(() { _translatedText = ''; _isSaved = false; }),
        onSave: _saveToHistory,
        onSendToChat: () => Navigator.pop(context, _translatedText.trim()),
        onMakeSentence: _makeSentence,
        onUndoSentence: _beforeSentence == null ? null : _undoSentence,
        sentenceBusy: _sentenceBusy,
        onWhatsApp: () {
          final text = _translatedText.trim();
          if (text.isEmpty) {
            CustomErrorUI.showSnackBar(context, 'Nothing to send yet — sign or type some text first');
            return;
          }
          showWhatsAppSendSheet(context, text);
        },
        onSendToContact: widget.pickMode
            ? null
            : () {
                final text = _translatedText.trim();
                if (text.isEmpty) {
                  CustomErrorUI.showSnackBar(context, 'Nothing to send yet — sign or type some text first');
                  return;
                }
                SelectRecipientScreen.open(context, text);
              },
      );
}
