import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/models/hd_media_model.dart';
import 'package:link_saver/services/hd_movies_service.dart';

void main() {
  group('HD Movies System Tests', () {
    test('HdMediaItem and HdQualityOption serialization', () {
      const quality = HdQualityOption(
        quality: '1080p',
        size: '1.2 GB',
        url: 'https://hubcloud.ist/drive/zzedg89yp5nnjiz',
        codec: '10Bit-HEVC',
        audio: 'Hindi DD+ 5.1',
        sourceName: 'HubCloud',
      );

      final qJson = quality.toJson();
      expect(qJson['quality'], '1080p');
      expect(qJson['size'], '1.2 GB');

      final qParsed = HdQualityOption.fromJson(qJson);
      expect(qParsed.quality, '1080p');
      expect(qParsed.sourceName, 'HubCloud');

      const episode = HdEpisodeItem(
        episodeNumber: 1,
        title: 'Episode 1',
        qualities: [quality],
      );

      final epJson = episode.toJson();
      expect(epJson['episodeNumber'], 1);
      final epParsed = HdEpisodeItem.fromJson(epJson);
      expect(epParsed.qualities.length, 1);
      expect(epParsed.qualities.first.quality, '1080p');

      final media = HdMediaItem(
        id: 'test_series_123',
        title: 'Stranger Things',
        posterUrl: 'https://image.tmdb.org/t/p/w500/test.jpg',
        category: 'Web Series',
        isSeries: true,
        postUrl: 'https://new6.hdhub4u.cl/stranger-things/',
        episodes: [episode],
        qualities: [quality],
      );

      final mediaJson = media.toJson();
      final mediaParsed = HdMediaItem.fromJson(mediaJson);
      expect(mediaParsed.isSeries, isTrue);
      expect(mediaParsed.episodes.length, 1);
      expect(mediaParsed.qualities.length, 1);
    });

    test('HdMoviesService stream resolution formatting', () async {
      final service = HdMoviesService.instance;
      // Direct mp4 url resolution
      final resolved = await service.resolvePlayableStreamUrl(
        'https://example.com/video.mp4',
        title: 'Test Video',
      );
      expect(resolved, 'https://example.com/video.mp4');
    });
  });
}
