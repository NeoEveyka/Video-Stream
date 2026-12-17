// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/models/framextv_model.dart';
import 'package:link_saver/services/framextv_service.dart';
import 'package:link_saver/views/plugins/framextv/framextv_catalog_screen.dart';
import 'package:link_saver/views/plugins/framextv/framextv_detail_screen.dart';
import 'package:link_saver/views/plugins/framextv/framextv_in_app_player.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

// 1x1 transparent PNG
const List<int> _kTransparentPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
];

typedef _HttpResponder = Future<({int statusCode, List<int> bodyBytes})> Function(Uri uri);

class _FakeHttpResponse implements io.HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _bytes;
  final io.HttpHeaders _headers = _FakeHttpHeaders();

  _FakeHttpResponse(this.statusCode, this._bytes);

  @override
  int get contentLength => _bytes.length;

  @override
  io.HttpHeaders get headers => _headers;

  @override
  io.HttpClientResponseCompressionState get compressionState =>
      io.HttpClientResponseCompressionState.notCompressed;

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => statusCode == 200 ? 'OK' : 'Error';

  @override
  List<io.RedirectInfo> get redirects => const [];

  @override
  io.X509Certificate? get certificate => null;

  @override
  io.HttpConnectionInfo? get connectionInfo => null;

  @override
  List<io.Cookie> get cookies => const [];

  @override
  Future<io.Socket> detachSocket() => throw UnimplementedError();

  @override
  Future<io.HttpClientResponse> redirect([String? method, Uri? url, bool? followLoops]) =>
      throw UnimplementedError();

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable(<List<int>>[_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpHeaders implements io.HttpHeaders {
  @override
  void forEach(void Function(String name, List<String> values) action) {}

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientRequest implements io.HttpClientRequest {
  @override
  final Uri uri;
  final _HttpResponder responder;
  final io.HttpHeaders _headers = _FakeHttpHeaders();

  @override
  Encoding encoding = utf8;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  int contentLength = -1;

  @override
  bool persistentConnection = true;

  _FakeHttpClientRequest(this.uri, this.responder);

  @override
  io.HttpHeaders get headers => _headers;

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
  }

  @override
  void add(List<int> data) {}

  @override
  Future<void> flush() async {}

  @override
  Future<io.HttpClientResponse> close() async {
    final res = await responder(uri);
    return _FakeHttpResponse(res.statusCode, res.bodyBytes);
  }

  @override
  Future<io.HttpClientResponse> get done => close();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClient implements io.HttpClient {
  final _HttpResponder responder;

  _FakeHttpClient(this.responder);

  @override
  bool autoUncompress = true;

  @override
  Duration? connectionTimeout;

  @override
  Future<io.HttpClientRequest> openUrl(String method, Uri url) async {
    return _FakeHttpClientRequest(url, responder);
  }

  @override
  Future<io.HttpClientRequest> getUrl(Uri url) async {
    return _FakeHttpClientRequest(url, responder);
  }

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockHttpOverrides extends io.HttpOverrides {
  final _HttpResponder responder;

  _MockHttpOverrides(this.responder);

  @override
  io.HttpClient createHttpClient(io.SecurityContext? context) => _FakeHttpClient(responder);
}

// ── Fake WebViewPlatform for testing FrameXTVInAppPlayerScreen ───────────────

class _FakeWebViewRecorder {
  final List<Uri> loadedUrls = [];
  int reloadCount = 0;
  void Function(String url)? onPageStarted;
  void Function(String url)? onPageFinished;
  void Function(WebResourceError error)? onWebResourceError;
}

class _FakeWebViewPlatform extends WebViewPlatform {
  final _FakeWebViewRecorder recorder;

  _FakeWebViewPlatform(this.recorder);

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) {
    return _FakePlatformWebViewController(params, recorder);
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) {
    return _FakePlatformNavigationDelegate(params, recorder);
  }

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) {
    return _FakePlatformWebViewWidget(params);
  }
}

class _FakePlatformWebViewController extends PlatformWebViewController {
  final _FakeWebViewRecorder recorder;

  _FakePlatformWebViewController(super.params, this.recorder) : super.implementation();

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> setUserAgent(String? userAgent) async {}

  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    recorder.loadedUrls.add(params.uri);
  }

  @override
  Future<void> reload() async {
    recorder.reloadCount++;
  }

  @override
  Future<void> runJavaScript(String javaScript) async {}
}

class _FakePlatformNavigationDelegate extends PlatformNavigationDelegate {
  final _FakeWebViewRecorder recorder;

  _FakePlatformNavigationDelegate(super.params, this.recorder) : super.implementation();

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback onNavigationRequest) async {}

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {
    recorder.onPageStarted = onPageStarted;
  }

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async {
    recorder.onPageFinished = onPageFinished;
  }

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async {
    recorder.onWebResourceError = onWebResourceError;
  }
}

class _FakePlatformWebViewWidget extends PlatformWebViewWidget {
  _FakePlatformWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(key: ValueKey('fake_webview_widget'));
  }
}

({int statusCode, List<int> bodyBytes}) _jsonResponse(Map<String, dynamic> json) {
  return (statusCode: 200, bodyBytes: utf8.encode(jsonEncode(json)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Mock path_provider & wakelock_plus channels safely
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => io.Directory.systemTemp.path);

    const wakelockBasicChannel = BasicMessageChannel<Object?>(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      StandardMessageCodec(),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(wakelockBasicChannel.name, (message) async {
      return const StandardMessageCodec().encodeMessage(<Object?>[null]);
    });
  });

  testWidgets(
    'FrameXTVCatalogScreen drops stale responses when switching Movies -> Series -> Anime rapidly',
    (tester) async {
      final moviesCompleter = Completer<void>();
      final seriesCompleter = Completer<void>();

      final prevOverrides = io.HttpOverrides.current;
      io.HttpOverrides.global = _MockHttpOverrides((uri) async {
        final path = uri.path;
        if (!uri.host.contains('tmdb') && !uri.host.contains('themoviedb')) {
          return (statusCode: 200, bodyBytes: _kTransparentPng);
        }

        if (path.contains('/trending/movie') || path.endsWith('/discover/movie')) {
          if (uri.queryParameters['with_genres'] == '16') {
            // Anime movies
            return _jsonResponse({
              'results': [
                {'id': 3001, 'title': 'Anime Feature One', 'media_type': 'movie', 'release_date': '2023-01-01'},
              ],
            });
          }
          await moviesCompleter.future;
          return _jsonResponse({
            'results': [
              {'id': 1001, 'title': 'Stale Movie One', 'media_type': 'movie', 'release_date': '2023-01-01'},
            ],
          });
        }

        if (path.contains('/trending/tv') ||
            path.endsWith('/tv/popular') ||
            (path.endsWith('/tv/top_rated')) ||
            (path.endsWith('/discover/tv') && uri.queryParameters['with_genres'] == '10765')) {
          if (path.endsWith('/tv/top_rated')) {
            // Shared endpoint — identify Anime vs Series via caller timing cleanly
            return _jsonResponse({
              'results': [
                {'id': 2099, 'name': 'Top Rated TV Item', 'media_type': 'tv', 'first_air_date': '2022-01-01'},
              ],
            });
          }
          await seriesCompleter.future;
          return _jsonResponse({
            'results': [
              {'id': 2001, 'name': 'Stale Series One', 'media_type': 'tv', 'first_air_date': '2022-01-01'},
            ],
          });
        }

        if (path.endsWith('/discover/tv')) {
          return _jsonResponse({
            'results': [
              {'id': 3002, 'name': 'Anime Fresh Title', 'media_type': 'tv', 'first_air_date': '2024-01-01'},
              {'id': 3003, 'name': 'Anime Fresh Second', 'media_type': 'tv', 'first_air_date': '2024-02-01'},
            ],
          });
        }

        return _jsonResponse({'results': []});
      });
      addTearDown(() => io.HttpOverrides.global = prevOverrides);

      await tester.pumpWidget(
        const MaterialApp(
          home: FrameXTVCatalogScreen(initialCategory: FrameXTVCategoryType.movies),
        ),
      );
      await tester.pump();

      // Rapidly switch Movies -> Series -> Anime before Movies/Series complete
      await tester.tap(find.byTooltip('Switch Category'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('TV Series (All Seasons)').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.byTooltip('Switch Category'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Japanese Anime').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Let Anime load first
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('FrameX Anime'), findsOneWidget);
      expect(find.text('Anime Fresh Title'), findsWidgets);

      // Now complete stale Movies and Series requests out of order
      moviesCompleter.complete();
      seriesCompleter.complete();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify Anime content stays intact and stale Movies/Series do NOT overwrite
      expect(find.text('FrameX Anime'), findsOneWidget);
      expect(find.text('Anime Fresh Title'), findsWidgets);
      expect(find.text('Stale Movie One'), findsNothing);
      expect(find.text('Stale Series One'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'FrameXTVDetailScreen prevents stale season overwrites and offers Retry on failed episode load',
    (tester) async {
      final season2Completer = Completer<void>();
      bool failSeason3 = true;

      final prevOverrides = io.HttpOverrides.current;
      io.HttpOverrides.global = _MockHttpOverrides((uri) async {
        final path = uri.path;
        if (!uri.host.contains('tmdb') && !uri.host.contains('themoviedb')) {
          return (statusCode: 200, bodyBytes: _kTransparentPng);
        }

        if (path.endsWith('/tv/9001')) {
          return _jsonResponse({
            'id': 9001,
            'name': 'Chrono Odyssey',
            'media_type': 'tv',
            'number_of_seasons': 3,
            'seasons': [
              {'id': 1, 'season_number': 1, 'name': 'Season 1', 'episode_count': 2},
              {'id': 2, 'season_number': 2, 'name': 'Season 2', 'episode_count': 2},
              {'id': 3, 'season_number': 3, 'name': 'Season 3', 'episode_count': 2},
            ],
          });
        }

        if (path.endsWith('/tv/9001/season/1')) {
          return _jsonResponse({
            'episodes': [
              {'id': 11, 'episode_number': 1, 'name': 'S1 Initial Episode', 'overview': 'Intro'},
            ],
          });
        }

        if (path.endsWith('/tv/9001/season/2')) {
          await season2Completer.future;
          return _jsonResponse({
            'episodes': [
              {'id': 21, 'episode_number': 1, 'name': 'Stale Season 2 Episode', 'overview': 'Stale'},
            ],
          });
        }

        if (path.endsWith('/tv/9001/season/3')) {
          if (failSeason3) {
            return (statusCode: 500, bodyBytes: utf8.encode('Server Error'));
          }
          return _jsonResponse({
            'episodes': [
              {'id': 31, 'episode_number': 1, 'name': 'Fresh Season 3 Episode', 'overview': 'Latest'},
            ],
          });
        }

        return _jsonResponse({'results': [], 'cast': []});
      });
      addTearDown(() => io.HttpOverrides.global = prevOverrides);

      const tvItem = FrameXTVItem(
        id: 9001,
        title: 'Chrono Odyssey',
        mediaType: 'tv',
        numberOfSeasons: 3,
        seasons: [
          FrameXTVSeason(id: 1, seasonNumber: 1, name: 'Season 1', episodeCount: 2),
          FrameXTVSeason(id: 2, seasonNumber: 2, name: 'Season 2', episodeCount: 2),
          FrameXTVSeason(id: 3, seasonNumber: 3, name: 'Season 3', episodeCount: 2),
        ],
      );

      await tester.binding.setSurfaceSize(const Size(430, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: FrameXTVDetailScreen(item: tvItem),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await tester.pump();

      expect(find.text('S1 Initial Episode'), findsOneWidget);

      // Scroll down to season selector chips cleanly
      final season2Finder = find.text('Season 2');
      await tester.ensureVisible(season2Finder);
      await tester.tap(season2Finder);
      await tester.pump();

      // Switch immediately to Season 3 before Season 2 completes
      final season3Finder = find.text('Season 3');
      await tester.ensureVisible(season3Finder);
      await tester.tap(season3Finder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // First Season 3 fetch failed -> Retry button should be rendered (not infinite spinner)
      expect(find.text('Retry'), findsOneWidget);

      // Complete stale Season 2 AFTER Season 3 error settled -> must NOT overwrite Season 3!
      season2Completer.complete();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Stale Season 2 Episode'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      // Allow Season 3 to succeed and tap Retry
      failSeason3 = false;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Fresh Season 3 Episode'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'FrameXTVInAppPlayerScreen auto-hides controls with restore pill, toggles immersive landscape, and cleans up on Back',
    (tester) async {
      final recorder = _FakeWebViewRecorder();
      final prevWebViewPlatform = WebViewPlatform.instance;
      WebViewPlatform.instance = _FakeWebViewPlatform(recorder);
      addTearDown(() {
        if (prevWebViewPlatform != null) {
          WebViewPlatform.instance = prevWebViewPlatform;
        }
      });

      final systemChromeCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        systemChromeCalls.add(call);
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      const movie = FrameXTVItem(
        id: 777,
        title: 'Test Cinema Stream',
        mediaType: 'movie',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const FrameXTVInAppPlayerScreen(item: movie),
                      ),
                    );
                  },
                  child: const Text('Launch Player'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch Player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Finish initial load so loading overlay clears
      recorder.onPageFinished?.call('https://example.com/embed');
      await tester.pump();
      expect(find.text('Test Cinema Stream'), findsOneWidget);

      // Controls auto-hide after 4 seconds, showing persistent restore pill
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Test Cinema Stream'), findsNothing);
      final restorePill = find.byKey(const ValueKey('framextv_show_controls_pill'));
      expect(restorePill, findsOneWidget);

      // Tapping restore pill brings back top bar controls
      await tester.tap(restorePill);
      await tester.pump();
      expect(find.text('Test Cinema Stream'), findsOneWidget);

      // Toggle landscape orientation -> sets immersiveSticky + landscape orientations
      systemChromeCalls.clear();
      await tester.tap(find.byTooltip('Rotate'));
      await tester.pump();
      expect(
        systemChromeCalls.any(
          (c) => c.method == 'SystemChrome.setEnabledSystemUIMode' && c.arguments == 'SystemUiMode.immersiveSticky',
        ),
        isTrue,
      );

      // Trigger main-frame WebView error -> renders Retry & Switch Server overlay
      recorder.onWebResourceError?.call(
        const WebResourceError(
          errorCode: -2,
          description: 'net::ERR_CONNECTION_TIMED_OUT',
          isForMainFrame: true,
        ),
      );
      await tester.pump();
      expect(find.text('Stream Failed to Load'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Switch Server'), findsOneWidget);

      // Press Back -> pops screen, loads about:blank to stop WebView audio, restores edgeToEdge & 4 orientations
      systemChromeCalls.clear();
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Launch Player'), findsOneWidget);
      expect(recorder.loadedUrls.last.toString(), equals('about:blank'));
      expect(
        systemChromeCalls.any(
          (c) => c.method == 'SystemChrome.setEnabledSystemUIMode' && c.arguments == 'SystemUiMode.edgeToEdge',
        ),
        isTrue,
      );
      expect(
        systemChromeCalls.any(
          (c) =>
              c.method == 'SystemChrome.setPreferredOrientations' &&
              (c.arguments as List).length == 4,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
