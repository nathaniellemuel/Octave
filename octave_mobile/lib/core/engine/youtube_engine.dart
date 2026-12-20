import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

class EngineException implements Exception {
  const EngineException(this.message);
  final String message;

  @override
  String toString() => 'EngineException: $message';
}

class EngineState {
  const EngineState({
    required this.videoId,
    required this.position,
    required this.duration,
    required this.playing,
    required this.buffering,
    required this.ended,
    required this.ad,
  });

  final String videoId;
  final Duration position;
  final Duration duration;
  final bool playing;
  final bool buffering;
  final bool ended;
  final bool ad;

  factory EngineState.fromMap(Map<String, dynamic> map) {
    final posSec = (map['position'] as num?)?.toDouble() ?? 0;
    final durSec = (map['duration'] as num?)?.toDouble() ?? 0;
    return EngineState(
      videoId: map['videoId'] as String? ?? '',
      position: Duration(milliseconds: (posSec * 1000).round().clamp(0, 86400000)),
      duration: Duration(milliseconds: (durSec * 1000).round().clamp(0, 86400000)),
      playing: map['playing'] == true,
      buffering: map['buffering'] == true,
      ended: map['ended'] == true,
      ad: map['ad'] == true,
    );
  }
}

class CapturedAudioStream {
  const CapturedAudioStream({
    required this.videoId,
    required this.cleanUrl,
    required this.mimeType,
    required this.contentLength,
    required this.capturedAt,
  });

  final String videoId;
  final String cleanUrl;
  final String mimeType;
  final int contentLength;
  final DateTime capturedAt;

  String get extension => mimeType.toLowerCase().contains('webm') ? 'webm' : 'm4a';

  bool get isFresh =>
      DateTime.now().difference(capturedAt) < const Duration(hours: 2);

  String formatBadge({Duration? durationFallback}) {
    final uri = Uri.tryParse(cleanUrl);
    final itag = uri?.queryParameters['itag'] ?? '';
    final durParam = double.tryParse(uri?.queryParameters['dur'] ?? '');
    final durSec = (durParam != null && durParam > 5)
        ? durParam
        : ((durationFallback?.inSeconds ?? 0) > 5
            ? durationFallback!.inSeconds.toDouble()
            : 0.0);

    final isOpus = mimeType.toLowerCase().contains('webm') ||
        mimeType.toLowerCase().contains('opus') ||
        itag == '251' ||
        itag == '250' ||
        itag == '249';
    final codec = isOpus ? 'OPUS' : 'AAC';

    int kbps;
    if (contentLength > 0 && durSec > 5) {
      kbps = ((contentLength * 8) / (durSec * 1000)).round().clamp(32, 512);
    } else {
      kbps = switch (itag) {
        '141' => 256,
        '251' => 128,
        '140' => 128,
        '250' => 70,
        '249' => 50,
        _ => 128,
      };
    }
    return '$codec • $kbps KBPS';
  }

  static CapturedAudioStream? fromRawUrl({
    required String videoId,
    required String rawUrl,
    String? mimeHint,
    int? clenHint,
    DateTime? now,
  }) {
    if (videoId.isEmpty || rawUrl.isEmpty) return null;
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;
    if (!uri.host.contains('googlevideo.com') ||
        !uri.path.contains('videoplayback')) {
      return null;
    }

    final params = Map<String, String>.from(uri.queryParameters);
    if (params['ump'] == '1') return null;

    final mime = params['mime'] ?? mimeHint ?? '';
    if (!mime.toLowerCase().startsWith('audio/')) return null;

    final clen = int.tryParse(params['clen'] ?? '') ?? clenHint ?? 0;

    params.remove('range');
    params.remove('rn');
    params.remove('rbuf');
    params.remove('ump');
    params.remove('srfvp');

    final cleanUri = uri.replace(queryParameters: params);
    return CapturedAudioStream(
      videoId: videoId,
      cleanUrl: cleanUri.toString(),
      mimeType: mime,
      contentLength: clen,
      capturedAt: now ?? DateTime.now(),
    );
  }
}

class YouTubeEngine extends ChangeNotifier {
  InAppWebViewController? _controller;
  Completer<void> _readyCompleter = Completer<void>();
  final StreamController<EngineState> _stateController =
      StreamController<EngineState>.broadcast();
  final Map<String, CapturedAudioStream> _capturedStreams = {};

  bool _isReady = false;
  String? _error;

  bool get isReady => _isReady;
  String? get error => _error;
  Stream<EngineState> get states => _stateController.stream;

  CapturedAudioStream? getCapturedStream(String videoId) {
    final stream = _capturedStreams[videoId];
    if (stream != null && stream.isFresh) return stream;
    return null;
  }

  void attachController(InAppWebViewController controller) {
    _controller = controller;
  }

  void onLoadStart() {
    if (_readyCompleter.isCompleted) {
      _readyCompleter = Completer<void>();
    }
    _isReady = false;
    _error = null;
    notifyListeners();
  }

  void markError(String message) {
    _error = message;
    if (!_readyCompleter.isCompleted) {
      _readyCompleter.completeError(EngineException(message));
    }
    notifyListeners();
  }

  void onMessage(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return;
      final type = decoded['type'] as String?;
      final data = decoded['data'];
      if (type == 'ready') {
        _isReady = true;
        _error = null;
        if (!_readyCompleter.isCompleted) {
          _readyCompleter.complete();
        }
        notifyListeners();
      } else if (type == 'state' && data is Map<String, dynamic>) {
        _stateController.add(EngineState.fromMap(data));
      } else if (type == 'audioStream' && data is Map<String, dynamic>) {
        final stream = CapturedAudioStream.fromRawUrl(
          videoId: data['videoId'] as String? ?? '',
          rawUrl: data['url'] as String? ?? '',
          mimeHint: data['mime'] as String?,
          clenHint: (data['clen'] as num?)?.toInt(),
        );
        if (stream != null) {
          _capturedStreams[stream.videoId] = stream;
        }
      }
    } catch (e) {
      debugPrint('YouTubeEngine message parse error: $e');
    }
  }

  Future<void> waitUntilReady({Duration timeout = const Duration(seconds: 20)}) async {
    if (_isReady) return;
    try {
      await _readyCompleter.future.timeout(timeout);
    } on TimeoutException {
      _error = 'YouTube Music engine timed out while initializing.';
      notifyListeners();
      throw const EngineException('YouTube Music engine timed out.');
    }
  }

  Future<Map<String, dynamic>> api(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    await waitUntilReady();
    final ctrl = _controller;
    if (ctrl == null) {
      throw const EngineException('WebView controller not attached');
    }
    final result = await ctrl.callAsyncJavaScript(
      functionBody: 'return await window.__octave.api(endpoint, body);',
      arguments: {'endpoint': endpoint, 'body': body},
    );
    if (result == null) {
      throw EngineException('Empty response from $endpoint');
    }
    if (result.error != null && result.error!.isNotEmpty) {
      throw EngineException('JS error on $endpoint: ${result.error}');
    }
    final raw = result.value;
    if (raw is! String || raw.isEmpty) {
      throw EngineException('Invalid payload from $endpoint');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw EngineException('Unexpected JSON root from $endpoint');
    }
    return decoded;
  }

  Future<void> play(String videoId) async {
    await waitUntilReady();
    final ctrl = _controller;
    if (ctrl == null) return;
    final safeId = jsonEncode(videoId);
    await ctrl.evaluateJavascript(source: 'window.__octave?.play($safeId);');
  }

  Future<void> pause() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    await ctrl.evaluateJavascript(source: 'window.__octave?.pause();');
  }

  Future<void> resume() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    await ctrl.evaluateJavascript(source: 'window.__octave?.resume();');
  }

  Future<void> seek(Duration position) async {
    final ctrl = _controller;
    if (ctrl == null) return;
    final seconds = position.inMilliseconds / 1000.0;
    await ctrl.evaluateJavascript(source: 'window.__octave?.seek($seconds);');
  }

  Future<void> setMuted(bool muted) async {
    final ctrl = _controller;
    if (ctrl == null) return;
    await ctrl.evaluateJavascript(source: 'window.__octave?.setMuted($muted);');
  }

  Future<void> reload() async {
    _error = null;
    _isReady = false;
    _readyCompleter = Completer<void>();
    notifyListeners();
    final ctrl = _controller;
    if (ctrl != null) {
      await ctrl.loadUrl(
        urlRequest: URLRequest(url: WebUri('https://music.youtube.com/')),
      );
    }
  }

  @override
  void dispose() {
    _stateController.close();
    super.dispose();
  }
}
