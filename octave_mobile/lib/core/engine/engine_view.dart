import 'dart:collection';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:provider/provider.dart';
import 'youtube_engine.dart';

class EngineView extends StatefulWidget {
  const EngineView({super.key});

  @override
  State<EngineView> createState() => _EngineViewState();
}

class _EngineViewState extends State<EngineView> {
  String? _bridgeScript;

  static const _mobileChromeUa =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  @override
  void initState() {
    super.initState();
    _loadScript();
  }

  Future<void> _loadScript() async {
    final script = await rootBundle.loadString('assets/js/octave_bridge.js');
    if (!mounted) return;
    setState(() {
      _bridgeScript = script;
    });
  }

  @override
  Widget build(BuildContext context) {
    final script = _bridgeScript;
    if (script == null) {
      return const SizedBox.shrink();
    }
    final engine = context.read<YouTubeEngine>();

    return InAppWebView(
      initialUrlRequest: URLRequest(
        url: WebUri('https://music.youtube.com/'),
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: script,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
      ]),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        userAgent: _mobileChromeUa,
        domStorageEnabled: true,
        useHybridComposition: true,
        supportZoom: false,
        useShouldOverrideUrlLoading: true,
      ),
      onWebViewCreated: (controller) {
        engine.attachController(controller);
        controller.addJavaScriptHandler(
          handlerName: 'octave',
          callback: (args) {
            if (args.isNotEmpty && args.first is String) {
              engine.onMessage(args.first as String);
            }
            return null;
          },
        );
      },
      onLoadStart: (controller, url) {
        engine.onLoadStart();
      },
      onLoadStop: (controller, url) async {
        await controller.evaluateJavascript(source: script);
      },
      onReceivedError: (controller, request, error) {
        if (request.isForMainFrame == true) {
          engine.markError('Failed to load YouTube Music: ${error.description}');
        }
      },
      shouldOverrideUrlLoading: (controller, navigationAction) async {
        final uri = navigationAction.request.url;
        if (uri == null) return NavigationActionPolicy.CANCEL;
        final scheme = uri.scheme.toLowerCase();
        if (scheme != 'http' && scheme != 'https') {
          return NavigationActionPolicy.CANCEL;
        }
        final host = uri.host.toLowerCase();
        final allowed = host.endsWith('youtube.com') ||
            host.endsWith('google.com') ||
            host.endsWith('googleusercontent.com') ||
            host.endsWith('googlevideo.com');
        if (!allowed) {
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
    );
  }
}
