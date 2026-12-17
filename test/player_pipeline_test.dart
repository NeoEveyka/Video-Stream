import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/app_media_kit_video_player.dart';
import 'package:link_saver/services/stream_preloader_service.dart';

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
    });

    test('ignores invalid or non-HTTP URLs and deduplicates hosts', () {
      StreamPreloaderService.startPreloading('');
      StreamPreloaderService.startPreloading('file:///storage/emulated/0/v.mp4');
      StreamPreloaderService.startPreloading('not a url');
      expect(StreamPreloaderService.primedHostCount, 0);

      StreamPreloaderService.startPreloading('https://cdn.example.invalid/a.mp4');
      StreamPreloaderService.startPreloading('https://cdn.example.invalid/b.mp4');
      expect(StreamPreloaderService.primedHostCount, 1);
      expect(StreamPreloaderService.containsHost('cdn.example.invalid'), isTrue);
    });

    test('evicts oldest entries to stay under 50 cached hosts', () {
      for (int i = 0; i < 65; i++) {
        StreamPreloaderService.startPreloading(
          'https://host$i.example.invalid/video.mp4',
        );
      }

      expect(StreamPreloaderService.primedHostCount, lessThanOrEqualTo(50));
      expect(StreamPreloaderService.containsHost('host0.example.invalid'), isFalse);
      expect(StreamPreloaderService.containsHost('host64.example.invalid'), isTrue);

      StreamPreloaderService.clear();
      expect(StreamPreloaderService.primedHostCount, 0);
    });
  });
}
