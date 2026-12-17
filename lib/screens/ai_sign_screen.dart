import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:permission_handler/permission_handler.dart';
import '../l10n/text.dart';
import '../services/ai_sign_service.dart';
import '../theme/app_colors.dart';

/// "AI Sign (beta)": record a few seconds of signing and let Gemini guess the
/// sign. For signs the on-device models do not know. Pops with the chosen text.
class AiSignScreen extends StatefulWidget {
  const AiSignScreen({super.key, required this.psl});
  final bool psl;
  @override
  State<AiSignScreen> createState() => _AiSignScreenState();
}

class _AiSignScreenState extends State<AiSignScreen> {
  static const _seconds = 4;
  final _service = AiSignService();
  CameraController? _cam;
  bool _denied = false;
  bool _recording = false;
  bool _thinking = false;
  int _left = _seconds;
  Timer? _timer;
  AiSignResult? _result;
  List<CameraDescription> _cams = [];
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final st = await Permission.camera.request();
    if (!st.isGranted) {
      if (mounted) setState(() => _denied = true);
      return;
    }
    try {
      _cams = await availableCameras();
      if (_cams.isEmpty) return;
      _index = _cams.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (_index < 0) _index = 0;
      await _open();
    } catch (e) {
      debugPrint('AiSign camera: $e');
    }
  }

  Future<void> _open() async {
    await _cam?.dispose();
    final c = CameraController(_cams[_index], ResolutionPreset.medium, enableAudio: false);
    _cam = c;
    await c.initialize();
    if (mounted) setState(() {});
  }

  Future<void> _flip() async {
    if (_cams.length < 2 || _recording || _thinking) return;
    _index = (_index + 1) % _cams.length;
    setState(() => _cam = null);
    await _open();
  }

  Future<void> _record() async {
    final c = _cam;
    if (c == null || !c.value.isInitialized || _recording || _thinking) return;
    setState(() {
      _result = null;
      _recording = true;
      _left = _seconds;
    });
    try {
      await c.startVideoRecording();
    } catch (e) {
      setState(() => _recording = false);
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (!mounted) return t.cancel();
      if (_left > 1) {
        setState(() => _left--);
        return;
      }
      t.cancel();
      await _finish();
    });
  }

  Future<void> _finish() async {
    final c = _cam;
    if (c == null) return;
    setState(() {
      _recording = false;
      _thinking = true;
    });
    try {
      final file = await c.stopVideoRecording();
      final bytes = await file.readAsBytes();
      final r = await _service.interpret(bytes, psl: widget.psl);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _result = const AiSignResult(error: 'Recording failed. Please try again.'));
    }
    if (mounted) setState(() => _thinking = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cam?.dispose();
    super.dispose();
  }

  Color _confColor(String c) => c == 'high'
      ? AppColors.success
      : c == 'medium'
          ? Colors.amber
          : Colors.orange;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    final name = widget.psl ? 'PSL' : 'ASL';
    final r = _result;
    return Scaffold(
      backgroundColor: AppColors.midnight,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        title: Text('AI Sign ($name) · Beta', overflow: TextOverflow.ellipsis),
        actions: [IconButton(icon: const Icon(Icons.flip_camera_ios_rounded), onPressed: _flip)],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(children: [
            Text('For signs the app does not know. Record one sign (about $_seconds seconds) and AI will make its best guess.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5, fontFamily: 'Poppins')),
            const SizedBox(height: 12),
            Container(
              height: h * 0.4,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: Colors.black,
                border: Border.all(color: _recording ? AppColors.error : AppColors.accent.withValues(alpha: 0.3), width: _recording ? 3 : 1.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Stack(fit: StackFit.expand, children: [
                  if (_denied)
                    Center(child: Text('Camera permission is needed', style: TextStyle(color: Colors.white.withValues(alpha: 0.7))))
                  else if (_cam != null && _cam!.value.isInitialized)
                    FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: _cam!.value.previewSize?.height ?? 1,
                        height: _cam!.value.previewSize?.width ?? 1,
                        child: CameraPreview(_cam!),
                      ),
                    )
                  else
                    const Center(child: CircularProgressIndicator()),
                  if (_recording)
                    Center(
                      child: Text('$_left',
                          style: TextStyle(fontSize: 72, fontWeight: FontWeight.w900, color: Colors.white.withValues(alpha: 0.85))),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (_recording || _thinking || _denied) ? null : _record,
                icon: Icon(_recording ? Icons.fiber_manual_record : Icons.auto_awesome_rounded),
                label: Flexible(
                  child: Text(
                      _recording ? 'Recording…' : _thinking ? 'AI is thinking…' : r == null ? 'Record sign' : 'Record again',
                      overflow: TextOverflow.ellipsis),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ),
            if (_thinking) const Padding(padding: EdgeInsets.only(top: 16), child: CircularProgressIndicator()),
            if (r != null) ...[const SizedBox(height: 16), _resultCard(r)],
          ]),
        ),
      ),
    );
  }

  Widget _resultCard(AiSignResult r) {
    if (!r.ok) {
      return _box(child: Text(r.error ?? 'No clear sign was seen. Keep your hand in view and try again.',
          style: const TextStyle(color: Colors.white70, fontFamily: 'Poppins')));
    }
    final text = r.english.isNotEmpty ? r.english : r.urdu;
    return _box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Flexible(
            child: Text(r.english.isNotEmpty ? r.english : r.sign,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'Poppins')),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: _confColor(r.confidence).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(10)),
            child: Text('${r.confidence} confidence', style: TextStyle(color: _confColor(r.confidence), fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ]),
        if (r.urdu.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(r.urdu, style: const TextStyle(color: Colors.white, fontSize: 20)),
        ],
        if (r.description.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(r.description, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12, fontFamily: 'Poppins')),
        ],
        const SizedBox(height: 8),
        Text('AI best guess (beta) — please check before using.',
            style: TextStyle(color: Colors.orange.shade300, fontSize: 11, fontFamily: 'Poppins')),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 8, children: [
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, text),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add to text'),
          ),
          if (r.english.isNotEmpty && r.urdu.isNotEmpty)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, r.urdu),
              child: const Text('Add Urdu'),
            ),
        ]),
      ]),
    );
  }

  Widget _box({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: child,
      );
}
