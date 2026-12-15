import '../engine/youtube_engine.dart';

abstract class InnerTubeTransport {
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  );
}

class WebViewTransport implements InnerTubeTransport {
  WebViewTransport(this._engine);

  final YouTubeEngine _engine;

  @override
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  ) {
    return _engine.api(endpoint, body);
  }
}
