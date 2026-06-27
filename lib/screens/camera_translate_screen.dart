import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_error_ui.dart';
import '../services/tflite_service.dart';
import '../services/landmark_processor.dart';
import '../services/prediction_smoother.dart';
import '../services/cloud_tts_service.dart';
import '../services/voice_guide_service.dart';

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
  bool _isProcessing = false;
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
  Timer? _inferenceTimer;

  final SignoraInferenceService _inferenceService = SignoraInferenceService();
  // Temporal majority-vote smoother — balanced window (3 of the last 4): fast
  // enough for real-time auto-add, but accurate enough to reject misreads.
  final PredictionSmoother _smoother =
      PredictionSmoother(bufferSize: 4, minVoteCount: 3);
  SignLanguage _selectedLanguage = SignLanguage.asl;
  bool _mlReady = false;

  // ── DEBUG instrumentation (temporary) ────────────────────────────────────
  // Saves every analyzed frame + its raw per-frame prediction into the app's
  // external files dir so they can be pulled with adb and replayed through the
  // Python reference pipeline to find where live accuracy diverges.
  // Set to false (or remove) before release.
  static const bool _kDebugSaveFrames = true;
  Directory? _dbgDir;
  int _dbgCount = 0;

  Future<void> _prepareDebugDir() async {
    try {
      final base = await getExternalStorageDirectory();
      if (base == null) return;
      final d = Directory('${base.path}/debug_frames');
      if (d.existsSync()) d.deleteSync(recursive: true); // fresh per session
      d.createSync(recursive: true);
      _dbgDir = d;
      _dbgCount = 0;
    } catch (_) {}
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
    try {
      await _inferenceService.loadModel(_selectedLanguage);
      if (mounted) setState(() => _mlReady = true);
    } catch (e) { debugPrint('Model load error: $e'); }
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
    await _cameraController?.dispose();
    // High resolution so hands further from the camera still have enough
    // pixels for MediaPipe to localise 21 landmarks (fixes "not detecting at
    // a distance"). Falls back gracefully on devices that can't do high.
    _cameraController = CameraController(desc, ResolutionPreset.high, enableAudio: false);
    await _cameraController!.initialize();
    if (!mounted) return;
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
    if (_kDebugSaveFrames) _prepareDebugDir();
    VoiceGuideService.instance.speak(
        'Translation started. Hold a sign in front of the camera and I will '
        'read each detected sign aloud.');
    setState(() { _isTranslating = true; _statusMessage = 'Scanning for hand...'; });
    // Sample as fast as the pipeline allows for near real-time auto-add. The
    // _isProcessing guard means cycles never overlap.
    _inferenceTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (!_isTranslating || _isProcessing) return;
      _runInference();
    });
  }

  void _stopTranslation() {
    _inferenceTimer?.cancel();
    _smoother.reset();
    _lastCommitted = '';
    if (_isTranslating && _translatedText.trim().isNotEmpty) {
      VoiceGuideService.instance
          .speak('Translation stopped. Your text so far is: $_translatedText');
    }
    setState(() { _isTranslating = false; _currentSign = ''; _statusMessage = 'Position hand in camera view'; });
  }

  Future<void> _runInference() async {
    if (!_isCameraReady || _cameraController == null || !_mlReady) return;
    _isProcessing = true;
    XFile? photo;
    String dbgTag = 'err'; // what happened to this frame (for the debug copy)
    try { photo = await _cameraController!.takePicture(); }
    catch (e) { _isProcessing = false; return; }

    try {
      if (mounted) setState(() => _statusMessage = 'Analyzing frame...');
      String? result;
      try {
        result = await _landmarkChannel
            .invokeMethod<String>('detectLandmarks', {'imagePath': photo.path})
            .timeout(const Duration(seconds: 20));
      } on TimeoutException {
        if (mounted) setState(() => _statusMessage = 'Timeout — model still loading, try again');
        return;
      } on PlatformException catch (e) {
        if (mounted) setState(() {
          _statusMessage = 'Detection error';
          _lastError = e.message ?? 'native crash (no message)';
        });
        return;
      } catch (e) {
        if (mounted) setState(() {
          _statusMessage = 'Detection error';
          _lastError = e.toString();
        });
        return;
      }
      if (result == null) {
        dbgTag = 'nohand';
        // Hand left the frame — clear the vote window AND the last-committed
        // sign, so re-showing the same sign adds it again.
        _smoother.reset();
        _lastCommitted = '';
        if (mounted) setState(() {
          _currentSign = '';
          _statusMessage = 'No hand detected — show your hand clearly';
        });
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
        dbgTag = 'badlm';
        if (mounted) setState(() => _statusMessage = 'Hand detected — hold sign steady');
        return;
      }

      final prediction = await _inferenceService.predictAsync(features);
      dbgTag = '${prediction.label}_${(prediction.confidence * 100).round()}';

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
      // DEBUG: keep a copy of the exact frame + what the model said about it.
      if (_kDebugSaveFrames && _dbgDir != null && photo != null) {
        try {
          _dbgCount++;
          File(photo.path).copySync(
              '${_dbgDir!.path}/f${_dbgCount.toString().padLeft(3, '0')}_$dbgTag.jpg');
        } catch (_) {}
      }
      try { File(photo!.path).deleteSync(); } catch (_) {}
      _isProcessing = false;
    }
  }

  Future<void> _switchLanguage(SignLanguage lang) async {
    if (lang == _selectedLanguage) return;
    _stopTranslation();
    _smoother.reset();
    setState(() { _selectedLanguage = lang; _mlReady = false; _translatedText = ''; });
    await _inferenceService.loadModel(lang);
    if (mounted) setState(() => _mlReady = true);
  }

  @override
  void dispose() {
    _inferenceTimer?.cancel();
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
      backgroundColor: isDark ? const Color(0xFF0F172A) : AppColors.background,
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
          const SizedBox(height: 40),
        ]),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool isDark) {
    final ic = isDark ? Colors.white : AppColors.darkBlue;
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF0F172A) : AppColors.background,
      elevation: 0, centerTitle: true,
      title: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: isDark ? const Color(0xFF1E293B) : AppColors.iconBg, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: _mlReady ? AppColors.success : Colors.orange, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(_mlReady ? 'AI Engine Ready' : 'Loading Model...',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _mlReady ? AppColors.primary : Colors.orange, fontFamily: 'Poppins')),
        ]),
      ),
      leading: Navigator.canPop(context)
          ? IconButton(icon: Icon(Icons.arrow_back_ios_new_rounded, color: ic, size: 20), onPressed: () => Navigator.pop(context))
          : null,
    );
  }

  Widget _buildLanguageSwitcher() => Row(children: [
    _langChip(label: 'English', lang: SignLanguage.asl), const SizedBox(width: 8),
    _langChip(label: 'Numbers', lang: SignLanguage.numbers), const SizedBox(width: 8),
    _langChip(label: 'Urdu', lang: SignLanguage.psl),
  ]);

  Widget _langChip({required String label, required SignLanguage lang}) {
    final active = _selectedLanguage == lang;
    return Expanded(child: GestureDetector(onTap: () => _switchLanguage(lang),
      child: AnimatedContainer(duration: const Duration(milliseconds: 200), padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: active ? AppColors.primary.withValues(alpha: 0.12) : Colors.white, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: active ? AppColors.primary : Colors.grey.shade200, width: active ? 1.5 : 1)),
        child: Center(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: active ? AppColors.primary : AppColors.textLight, fontFamily: 'Poppins'))))));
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
    if (_currentSign.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(gradient: const LinearGradient(colors: [AppColors.primary, AppColors.secondary]), borderRadius: BorderRadius.circular(20),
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
        'language': _selectedLanguage == SignLanguage.psl
            ? 'Urdu'
            : (_selectedLanguage == SignLanguage.numbers ? 'Numbers' : 'English'),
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
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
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
              color: isDark ? Colors.white : const Color(0xFF1A1A2E),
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
        gradient: LinearGradient(colors: _isTranslating ? [AppColors.error, const Color(0xFFD9383A)] : [AppColors.primary, AppColors.secondary]),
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
    final innerBg = isDark ? const Color(0xFF0F172A) : AppColors.background;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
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
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: Color(0xFFF1F4F8))),

        // ── Editable output box — signs auto-fill here; user can also type ──
        Container(
          decoration: BoxDecoration(
            color: innerBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE9EDF3)),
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
                _selectedLanguage == SignLanguage.asl
                    ? 'English Model'
                    : (_selectedLanguage == SignLanguage.numbers ? 'Numbers Model' : 'Urdu Model'),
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
                      : (isDark ? Colors.white10 : const Color(0xFFEDF2FF)),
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
