import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Downloads sign videos once and keeps them on the phone, so the Words grid
/// can play many of them without streaming 10 MB per card every time.
/// At most [_maxParallel] downloads run at once and the cache is trimmed to
/// [_maxBytes] (oldest first).
class SignVideoCache {
  SignVideoCache._();
  static final SignVideoCache instance = SignVideoCache._();

  static const _maxParallel = 4;
  static const _maxBytes = 300 * 1024 * 1024;

  final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 15)));
  final Map<String, Future<File?>> _inFlight = {};
  final List<Completer<void>> _waiting = [];
  int _running = 0;
  Directory? _dir;

  Future<Directory> _cacheDir() async {
    final d = _dir ??= Directory(
        '${(await getApplicationSupportDirectory()).path}/sign_videos');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  final Map<String, Completer<void>> _queued = {};

  /// Local file for [url], downloading it first if needed. Null on failure.
  /// Called when the user opens a word: it jumps the queue, so a pile of
  /// background prefetches can never delay it.
  Future<File?> fileFor(String url) {
    final waiting = _queued.remove(url);
    if (waiting != null && _waiting.remove(waiting)) {
      _running++; // extra slot for the urgent download; released as usual
      waiting.complete();
    }
    return _inFlight.putIfAbsent(url, () => _load(url).whenComplete(() {
          _inFlight.remove(url);
        }));
  }

  // ── Background warm-up queue ──────────────────────────────────────────
  // Cards that are on screen queue their video here. At most [_prefetchMax]
  // run at once, newest (= what the user is looking at now) first, and a card
  // that scrolls away removes itself. A word the user opens bypasses all this.
  static const _prefetchMax = 2;
  final List<String> _pq = [];
  int _pRunning = 0;

  void prefetch(String url) {
    if (_inFlight.containsKey(url) || _pq.contains(url)) return;
    _pq.add(url);
    _pump();
  }

  void cancelPrefetch(String url) => _pq.remove(url);

  void _pump() {
    while (_pRunning < _prefetchMax && _pq.isNotEmpty) {
      final u = _pq.removeLast();
      _pRunning++;
      fileFor(u).whenComplete(() {
        _pRunning--;
        _pump();
      });
    }
  }

  Future<File?> _load(String url) async {
    try {
      final dir = await _cacheDir();
      final name = Uri.parse(url).pathSegments.last;
      final file = File('${dir.path}/$name');
      if (await file.exists() && await file.length() > 0) {
        await file.setLastModified(DateTime.now());
        return file;
      }
      await _acquire(url);
      try {
        final tmp = '${file.path}.part';
        Object? lastError;
        // The hosts are slow / flaky: try up to 3 times before giving up.
        for (var attempt = 0; attempt < 3; attempt++) {
          try {
            await _dio.download(url, tmp,
                options: Options(
                    receiveTimeout: const Duration(seconds: 45),
                    sendTimeout: const Duration(seconds: 15),
                    headers: {'User-Agent': 'Mozilla/5.0'}));
            await File(tmp).rename(file.path);
            lastError = null;
            break;
          } catch (e) {
            lastError = e;
            try {
              final t = File(tmp);
              if (await t.exists()) await t.delete();
            } catch (_) {}
            await Future<void>.delayed(Duration(milliseconds: 600 * (attempt + 1)));
          }
        }
        if (lastError != null) throw lastError;
      } finally {
        _release();
      }
      unawaited(_trim());
      return file;
    } catch (e) {
      debugPrint('SignVideoCache: $url -> $e');
      return null;
    }
  }

  Future<void> _acquire(String url) async {
    if (_running < _maxParallel) {
      _running++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    _queued[url] = c;
    await c.future;
    _queued.remove(url);
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      // Newest request first: that is what is on screen right now.
      _waiting.removeLast().complete();
    } else {
      _running--;
    }
  }

  Future<void> _trim() async {
    try {
      final dir = await _cacheDir();
      final files = <File>[
        await for (final f in dir.list())
          if (f is File && f.path.endsWith('.mp4')) f
      ];
      var total = 0;
      final stats = <File, FileStat>{};
      for (final f in files) {
        final s = await f.stat();
        stats[f] = s;
        total += s.size;
      }
      if (total <= _maxBytes) return;
      files.sort((a, b) => stats[a]!.modified.compareTo(stats[b]!.modified));
      for (final f in files) {
        if (total <= _maxBytes) break;
        total -= stats[f]!.size;
        await f.delete();
      }
    } catch (_) {}
  }
}
