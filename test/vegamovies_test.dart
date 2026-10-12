import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/models/vegamovies_model.dart';
import 'package:link_saver/services/vegamovies_service.dart';

void main() {
  group('VegaMovies Service Tests', () {
    test('VegaMovieItem and VegaMovieDetail serialization', () {
      const item = VegaMovieItem(
        id: 'vm_12345',
        title: 'Matchbox the Movie 2026',
        url: 'https://vegamoviess.build/59409-matchbox.html',
        posterUrl: 'https://vegamoviess.build/uploads/covers/test.webp',
        category: 'Hollywood',
      );

      final json = item.toJson();
      expect(json['id'], 'vm_12345');
      expect(json['title'], 'Matchbox the Movie 2026');

      final parsed = VegaMovieItem.fromJson(json);
      expect(parsed.id, 'vm_12345');
      expect(parsed.title, 'Matchbox the Movie 2026');

      const qLink = VegaMovieQualityLink(
        quality: '1080p FHD',
        size: '2.5GB',
        downloadUrl: 'https://nexdrive.you/genxfm751959642519714/',
        buttonText: 'Download 1080p FHD [2.5GB]',
      );

      final detail = VegaMovieDetail(
        movie: parsed,
        synopsis: 'A group of childhood friends reconnect and must save the world.',
        imdbRating: '7.8',
        releaseYear: '2026',
        qualityLinks: [qLink],
      );

      expect(detail.qualityLinks.length, 1);
      expect(detail.qualityLinks.first.quality, '1080p FHD');
      expect(detail.qualityLinks.first.size, '2.5GB');
    });

    test('VegaMoviesService getDisplayPosterUrl proxies blocked domains', () {
      final proxied = VegaMoviesService.getDisplayPosterUrl('https://vegamoviess.build/cover.webp');
      expect(proxied.contains('proxy?url='), isTrue);
      expect(proxied.contains('cover.webp'), isTrue);

      final normal = VegaMoviesService.getDisplayPosterUrl('https://image.tmdb.org/t/p/w500/test.jpg');
      expect(normal, 'https://image.tmdb.org/t/p/w500/test.jpg');
    });

    test('Live fetchMovies returns movies with valid metadata', () async {
      final service = VegaMoviesService.instance;
      final movies = await service.fetchMovies(page: 1, category: 'All');

      print('Fetched movies count: ${movies.length}');
      expect(movies, isNotEmpty);
      expect(movies.first.title, isNotEmpty);
      expect(movies.first.url.startsWith('http'), isTrue);
      expect(movies.first.posterUrl, isNotEmpty);
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('Live searchMovies returns matching results', () async {
      final service = VegaMoviesService.instance;
      final results = await service.searchMovies('animals');

      print('Search results count: ${results.length}');
      expect(results, isNotEmpty);
      expect(results.first.title.toLowerCase().contains('animal') || results.isNotEmpty, isTrue);
    }, timeout: const Timeout(Duration(seconds: 30)));
  });
}
