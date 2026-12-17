import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/app_media_kit_video_player.dart';
import 'package:link_saver/services/stream_preloader_service.dart';
import 'package:link_saver/views/player/fullscreen_video_player.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  final Map<int, StreamController<VideoEvent>> _controllers = {};
  int _nextId = 1;

  @override
  Future<void> init() async {}

  @override
  Future<void> dispose(int playerId) async {
    final c = _controllers.remove(playerId);
    if (c != null && !c.isClosed) {
      unawaited(c.close());
    }
  }

  @override
  Future<int?> create(DataSource dataSource) async {
    final id = _nextId++;
    late final StreamController<VideoEvent> controller;
    controller = StreamController<VideoEvent>.broadcast(
      onListen: () {
        scheduleMicrotask(() {
          if (!controller.isClosed) {
            controller.add(
              VideoEvent(
                eventType: VideoEventType.initialized,
                size: const Size(1280, 720),
                duration: const Duration(minutes: 5),
              ),
            );
          }
        });
      },
    );
    _controllers[id] = controller;
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) =>
      _controllers[playerId]!.stream;

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Widget buildView(int playerId) => const SizedBox.shrink();
}

void main() {
  group('AppMediaKitVideoPlayer serialized seek queue', () {
    test(
      'executes one seek at a time and coalesces rapid pending targets to latest',
      () async {
        final player = AppMediaKitVideoPlayer.instance;
        final executedTargets = <Duration>[];
        final firstSeekGate = Completer<void>();
        int concurrentCount = 0;
        int maxConcurrentCount = 0;

        Future<void> executor(Duration target) async {
          concurrentCount++;
          if (concurrentCount > maxConcurrentCount) {
            maxConcurrentCount = concurrentCount;
          }
          executedTargets.add(target);
          if (executedTargets.length == 1) {
            await firstSeekGate.future;
          }
          concurrentCount--;
        }

        // Fire first seek (blocks on gate), then enqueue 3 rapid targets while in-flight
        final f1 = player.enqueueSeekSerialized(
          1001,
          const Duration(seconds: 10),
          hasActivePlayer: () => true,
          executeSeek: executor,
        );
        final f2 = player.enqueueSeekSerialized(
          1001,
          const Duration(seconds: 20),
          hasActivePlayer: () => true,
          executeSeek: executor,
        );
        final f3 = player.enqueueSeekSerialized(
          1001,
          const Duration(seconds: 30),
          hasActivePlayer: () => true,
          executeSeek: executor,
        );
        final f4 = player.enqueueSeekSerialized(
          1001,
          const Duration(seconds: 40),
          hasActivePlayer: () => true,
          executeSeek: executor,
        );

        await Future<void>.delayed(Duration.zero);
        expect(executedTargets, [const Duration(seconds: 10)]);
        expect(maxConcurrentCount, 1);

        // Release first seek; only the latest coalesced target (40s) should run next
        firstSeekGate.complete();
        await Future.wait([f1, f2, f3, f4]);

        expect(maxConcurrentCount, 1);
        expect(executedTargets, [
          const Duration(seconds: 10),
          const Duration(seconds: 40),
        ]);
      },
    );

    test('clamps negative targets to Duration.zero', () async {
      final player = AppMediaKitVideoPlayer.instance;
      final executed = <Duration>[];

      await player.enqueueSeekSerialized(
        1002,
        const Duration(seconds: -5),
        hasActivePlayer: () => true,
        executeSeek: (target) async {
          executed.add(target);
        },
      );

      expect(executed, [Duration.zero]);
    });
  });

  group('StreamPreloaderService DNS prewarming & bounded cache', () {
    setUp(() {
      StreamPreloaderService.clear();
      StreamPreloaderService.debugLookupOverride = (_) async => [];
    });

    tearDown(() {
      StreamPreloaderService.debugLookupOverride = null;
    });

    test('ignores invalid or non-HTTP URLs and deduplicates hosts', () {
      StreamPreloaderService.startPreloading('');
      StreamPreloaderService.startPreloading('file:///storage/emulated/0/v.mp4');
      StreamPreloaderService.startPreloading('not a url');
      expect(StreamPreloaderService.primedHostCount, 0);

      StreamPreloaderService.startPreloading('https://cdn.localhost/a.mp4');
      StreamPreloaderService.startPreloading('https://cdn.localhost/b.mp4');
      expect(StreamPreloaderService.primedHostCount, 1);
      expect(StreamPreloaderService.containsHost('cdn.localhost'), isTrue);
    });

    test('evicts oldest entries to stay under 50 cached hosts', () {
      for (int i = 0; i < 65; i++) {
        StreamPreloaderService.startPreloading(
          'https://host$i.localhost/video.mp4',
        );
      }

      expect(StreamPreloaderService.primedHostCount, lessThanOrEqualTo(50));
      expect(StreamPreloaderService.containsHost('host0.localhost'), isFalse);
      expect(StreamPreloaderService.containsHost('host64.localhost'), isTrue);

      StreamPreloaderService.clear();
      expect(StreamPreloaderService.primedHostCount, 0);
    });
  });

  group('FullScreenVideoPlayer seek & auto-next guards', () {
    test('suppresses isNearEnd while seeking, scrubbing, or within 1500ms of seek', () {
      final now = DateTime(2026, 12, 17, 10, 0, 10);
      const dur = Duration(minutes: 5);

      // Active seek suppresses auto-next even at EOF
      expect(
        FullScreenVideoPlayer.shouldTriggerFullscreenNearEnd(
          isInitialized: true,
          isCompleted: false,
          position: dur,
          duration: dur,
          isPlaying: false,
          isBuffering: false,
          isSeeking: true,
          isScrubbing: false,
          lastUserSeekAt: null,
          autoPlayNext: true,
          now: now,
        ),
        isFalse,
      );

      // Scrubbing suppresses auto-next
      expect(
        FullScreenVideoPlayer.shouldTriggerFullscreenNearEnd(
          isInitialized: true,
          isCompleted: false,
          position: dur,
          duration: dur,
          isPlaying: false,
          isBuffering: false,
          isSeeking: false,
          isScrubbing: true,
          lastUserSeekAt: null,
          autoPlayNext: true,
          now: now,
        ),
        isFalse,
      );

      // Within 1500ms of user seek suppresses auto-next (including boundary == 1500ms)
      expect(
        FullScreenVideoPlayer.shouldTriggerFullscreenNearEnd(
          isInitialized: true,
          isCompleted: true,
          position: dur,
          duration: dur,
          isPlaying: false,
          isBuffering: false,
          isSeeking: false,
          isScrubbing: false,
          lastUserSeekAt: now.subtract(const Duration(milliseconds: 1500)),
          autoPlayNext: true,
          now: now,
        ),
        isFalse,
      );

      // After >1500ms and settled near end, auto-next triggers normally
      expect(
        FullScreenVideoPlayer.shouldTriggerFullscreenNearEnd(
          isInitialized: true,
          isCompleted: false,
          position: dur - const Duration(milliseconds: 500),
          duration: dur,
          isPlaying: false,
          isBuffering: false,
          isSeeking: false,
          isScrubbing: false,
          lastUserSeekAt: now.subtract(const Duration(milliseconds: 1501)),
          autoPlayNext: true,
          now: now,
        ),
        isTrue,
      );
    });

    testWidgets(
      'cancels _doubleTapSeekDebounceTimer and _seekStallWatchdog cleanly on dispose',
      (WidgetTester tester) async {
        final previousPlatform = VideoPlayerPlatform.instance;
        VideoPlayerPlatform.instance = _FakeVideoPlayerPlatform();
        addTearDown(() {
          VideoPlayerPlatform.instance = previousPlatform;
        });

        final controller = VideoPlayerController.networkUrl(
          Uri.parse('https://example.invalid/video.mp4'),
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FullScreenVideoPlayer(
                controller: controller,
                isPortrait: false,
                title: 'Test Stream',
                ambientModeEnabled: false,
                hasNext: true,
                onNext: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        // Trigger double-tap on right side to schedule 220ms _doubleTapSeekDebounceTimer
        final center = tester.getCenter(find.byType(FullScreenVideoPlayer));
        final rightTapPos = Offset(center.dx + 150, center.dy);
        await tester.tapAt(rightTapPos);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(rightTapPos);
        await tester.pump(const Duration(milliseconds: 250));

        // Trigger another double-tap so both _seekStallWatchdog (5s) and _doubleTapSeekDebounceTimer (220ms) are active
        await tester.tapAt(rightTapPos);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(rightTapPos);
        await tester.pump(const Duration(milliseconds: 50));
        // Dispose widget immediately while timers are pending; testWidgets asserts no timers leak
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.runAsync(() => controller.dispose());
      },
    );
  });
}
