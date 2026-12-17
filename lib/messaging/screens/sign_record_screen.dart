import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../theme/app_colors.dart';
import '../sign_clip.dart';

/// Records a short sign as hand movement (no video is stored or uploaded) and
/// pops with a [SignClip] if the user taps Send.
///
/// Flow: ready -> 3 s countdown -> recording (up to 5 s, or tap Stop) ->
/// review (the same animation the receiver will see) -> Send / Record again.
class SignRecordScreen extends StatefulWidget {
  final String recipientName;
  const SignRecordScreen({super.key, required this.recipientName});

  @override
  State<SignRecordScreen> createState() => _SignRecordScreenState();
}

enum _Phase { preparing, ready, countdown, recording, review }

class _SignRecordScreenState extends State<SignRecordScreen> {
  static const _channel = MethodChannel('com.example.signora/hand_landmark');

  CameraController? _cam;
  List<CameraDescription> _cams = [];
  int _camIndex = 0;
  _Phase _phase = _Phase.preparing;
  String? _error;

  int _count = 3;
  Timer? _countTimer;
  final List<List<List<Offset>?>> _frames = [];
  double _aspect = 4 / 3;
  DateTime _lastTake = DateTime(2000);
  bool _busy = false;
  bool _handNow = false;
  SignClip? _clip;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final st = await Permission.camera.request();
    if (!st.isGranted) {
      if (mounted) setState(() => _error = 'Camera permission is needed to record a sign.');
      return;
    }
    try {
      _cams = await availableCameras();
      if (_cams.isEmpty) {
        if (mounted) setState(() => _error = 'No camera found.');
        return;
      }
      // Front camera first: you sign while looking at the screen.
      final front = _cams.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      _camIndex = front == -1 ? 0 : front;
      await _setup();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start the camera.');
    }
  }

  Future<void> _setup() async {
    await _cam?.dispose();
    final c = CameraController(_cams[_camIndex], ResolutionPreset.medium,
        enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
    _cam = c;
    await c.initialize();
    if (!mounted) return;
    setState(() => _phase = _Phase.ready);
  }

  Future<void> _flip() async {
    if (_cams.length < 2 || _phase != _Phase.ready) return;
    setState(() => _phase = _Phase.preparing);
    _camIndex = (_camIndex + 1) % _cams.length;
    await _setup();
  }

  void _startCountdown() {
    _frames.clear();
    setState(() {
      _phase = _Phase.countdown;
      _count = 3;
    });
    _countTimer?.cancel();
    _countTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_count <= 1) {
        t.cancel();
        _startRecording();
      } else if (mounted) {
        setState(() => _count--);
      }
    });
  }

  Future<void> _startRecording() async {
    final c = _cam;
    if (c == null || !mounted) return;
    setState(() => _phase = _Phase.recording);
    try {
      await c.startImageStream(_onFrame);
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.ready);
    }
  }

  void _onFrame(CameraImage img) {
    if (_phase != _Phase.recording || _busy) return;
    final now = DateTime.now();
    if (now.difference(_lastTake).inMilliseconds < SignClip.frameMs) return;
    _lastTake = now;
    _busy = true;
    _detect(img).whenComplete(() => _busy = false);
  }

  Future<void> _detect(CameraImage image) async {
    final cam = _cam;
    if (cam == null) return;
    String? result;
    try {
      final p = image.planes;
      result = await _channel.invokeMethod<String>('detectLandmarksYuv', {
        'width': image.width,
        'height': image.height,
        'rotation': cam.description.sensorOrientation,
        'y': p[0].bytes,
        'u': p[1].bytes,
        'v': p[2].bytes,
        'yRowStride': p[0].bytesPerRow,
        'uvRowStride': p[1].bytesPerRow,
        'uvPixelStride': p[1].bytesPerPixel ?? 1,
      }).timeout(const Duration(seconds: 5));
    } catch (_) {
      return; // drop this frame
    }
    if (!mounted || _phase != _Phase.recording) return;

    final slots = <List<Offset>?>[null, null];
    if (result != null) {
      final json = jsonDecode(result) as Map<String, dynamic>;
      final w = (json['w'] as num?)?.toDouble() ?? 0;
      final h = (json['h'] as num?)?.toDouble() ?? 0;
      if (w > 0 && h > 0) _aspect = h / w;
      for (final hand in (json['hands'] as List<dynamic>? ?? const [])) {
        final m = hand as Map<String, dynamic>;
        final pts = [
          for (final pt in m['points'] as List<dynamic>)
            Offset(((pt as List)[0] as num).toDouble(),
                (pt[1] as num).toDouble())
        ];
        if (pts.length != 21) continue;
        final slot = m['side'] == 'Left' ? 0 : 1;
        if (slots[slot] == null) {
          slots[slot] = pts;
        } else {
          slots[1 - slot] ??= pts;
        }
      }
    }
    _frames.add(slots);
    final has = slots[0] != null || slots[1] != null;
    if (has != _handNow || _frames.length % 5 == 0) {
      setState(() => _handNow = has);
    }
    if (_frames.length >= SignClip.maxFrames) _stopRecording();
  }

  Future<void> _stopRecording() async {
    if (_phase != _Phase.recording) return;
    _phase = _Phase.review; // stop collecting immediately
    try {
      await _cam?.stopImageStream();
    } catch (_) {}
    // Trim empty frames at the start and end.
    bool has(List<List<Offset>?> f) => f[0] != null || f[1] != null;
    var a = _frames.indexWhere(has);
    var b = _frames.lastIndexWhere(has);
    if (a == -1 || b - a + 1 < 6) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.ready;
        _handNow = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              "Your hand wasn't seen clearly. Keep it in view, with good light, and try again.")));
      return;
    }
    final clip = SignClip(_aspect, _frames.sublist(a, b + 1));
    if (!mounted) return;
    setState(() {
      _clip = clip;
      _phase = _Phase.review;
    });
  }

  @override
  void dispose() {
    _countTimer?.cancel();
    final c = _cam;
    _cam = null;
    () async {
      try {
        if (c != null && c.value.isStreamingImages) await c.stopImageStream();
      } catch (_) {}
      await c?.dispose();
    }();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.midnight,
      appBar: AppBar(
        backgroundColor: AppColors.midnight,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text('Sign to ${widget.recipientName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        actions: [
          if (_cams.length > 1 && _phase == _Phase.ready)
            IconButton(
                tooltip: 'Switch camera',
                onPressed: _flip,
                icon: const Icon(Icons.cameraswitch_rounded)),
        ],
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 15))));
    }
    if (_phase == _Phase.preparing || _cam == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_phase == _Phase.review && _clip != null) return _review();

    final c = _cam!;
    return Column(children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(fit: StackFit.expand, children: [
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: c.value.previewSize?.height ?? 480,
                  height: c.value.previewSize?.width ?? 640,
                  child: CameraPreview(c),
                ),
              ),
              if (_phase == _Phase.countdown)
                Center(
                    child: Text('$_count',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 96,
                            fontWeight: FontWeight.bold,
                            shadows: [Shadow(blurRadius: 12)]))),
              if (_phase == _Phase.recording)
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(14)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.fiber_manual_record,
                          size: 14,
                          color: _handNow ? Colors.redAccent : Colors.orange),
                      const SizedBox(width: 6),
                      Text(
                          _handNow
                              ? 'Recording ${_frames.length ~/ 10}s'
                              : 'Show your hand',
                          style: const TextStyle(color: Colors.white)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(children: [
          Text(
              _phase == _Phase.recording
                  ? 'Make your sign now. Tap Stop when you finish.'
                  : 'Keep your hands in view and well lit. Up to 5 seconds.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _phase == _Phase.recording
                    ? Colors.redAccent
                    : AppColors.secondary,
                foregroundColor: _phase == _Phase.recording
                    ? Colors.white
                    : AppColors.midnight,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: switch (_phase) {
                _Phase.ready => _startCountdown,
                _Phase.recording => _stopRecording,
                _ => null,
              },
              icon: Icon(_phase == _Phase.recording
                  ? Icons.stop_rounded
                  : Icons.fiber_manual_record_rounded),
              label: Text(
                  _phase == _Phase.recording ? 'Stop' : 'Start recording',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _review() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        const Text('This is what will be sent',
            style: TextStyle(
                color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text('Only your hand movement is sent, not your face or video.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white60, fontSize: 12.5)),
        const Spacer(),
        Builder(builder: (ctx) {
          final mq = MediaQuery.of(ctx).size;
          final side = [300.0, mq.width - 40, mq.height * 0.4]
              .reduce((a, b) => a < b ? a : b);
          return SignClipPlayer(clip: _clip, size: side);
        }),
        const Spacer(),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => setState(() {
                _clip = null;
                _phase = _Phase.ready;
              }),
              icon: const Icon(Icons.replay_rounded),
              label: const Text('Record again'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.button,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => Navigator.pop(context, _clip),
              icon: const Icon(Icons.send_rounded),
              label: const Text('Send'),
            ),
          ),
        ]),
      ]),
    );
  }
}
