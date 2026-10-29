import 'package:flutter_test/flutter_test.dart';
import 'package:link_saver/services/hd_movies_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('HdMoviesService extracts all episodes from Section/Heading based HDHub4u series page', () {
    const mockHtml = '''
    <div class="content">
      <h4><span><strong>EPiSODE 1</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1864146615">Drive</a> | <a href="https://hubcdn.club/file/drkCAkGIANfrPG3tclXELfog3">Instant</a> | <a href="https://hdstream4u.com/file/xg70wuyh19tw">WATCH</a></h4>
      <h4>1080p - <a href="https://hubdrive.bar/file/2226009562">Drive</a> | <a href="https://hubcdn.club/file/EWRwhhX8KfuFnWfECtuDZOwYv">Instant</a></h4>

      <h4><span><strong>EPiSODE 2</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1981342284">Drive</a> | <a href="https://hubcdn.club/file/pxsVmWcvdv2ms8D0tA5BStDLI">Instant</a> | <a href="https://hdstream4u.com/file/fxpgisv1wnn7">WATCH</a></h4>
      <h4>1080p - <a href="https://hubdrive.bar/file/2144186632">Drive</a></h4>

      <h4><span><strong>EPiSODE 3</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1833454532">Drive</a> | <a href="https://hubcdn.club/file/11xWNy0FjkZ12F9z2Z68QurmE">Instant</a></h4>

      <h4><span><strong>EPiSODE 4</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1935811864">Drive</a> | <a href="https://hubcdn.club/file/ctEqDqOmF5ZoyYgXoeUMjAu40">Instant</a></h4>

      <h4><span><strong>EPiSODE 5</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1980649864">Drive</a> | <a href="https://hubcdn.club/file/3G4ZvBz33a1cOGtdMGGT6cCe2">Instant</a></h4>

      <h4><span><strong>EPiSODE 6</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1960381928">Drive</a> | <a href="https://hubcdn.club/file/6TQNLLahSZx4jmI8jo29kAMuI">Instant</a></h4>

      <h4><span><strong>EPiSODE 7</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1973802783">Drive</a> | <a href="https://hubcdn.club/file/Vw6cN9VcxBA0zQ8UQzx2urHSW">Instant</a></h4>

      <h4><span><strong>EPiSODE 8</strong></span></h4>
      <h4>720p - <a href="https://hubdrive.bar/file/1886785043">Drive</a> | <a href="https://hubcdn.club/file/WbwDlAtwQitnrzK58IBdWphaD">Instant</a> | <a href="https://hdstream4u.com/file/zh7nsnhtcia6">WATCH</a></h4>
      <h4>1080p - <a href="https://hubdrive.bar/file/2097753591">Drive</a> | <a href="https://hubcdn.club/file/ugqhvGqIdXAz4U1oMQsWRRniI">Instant</a></h4>
    </div>
    <div id="comments">
      <!-- comments section that should be ignored -->
      <a href="/other-series">Other Series EP 12 ADDED</a>
    </div>
    ''';

    final episodes = HdMoviesService.instance.parseEpisodes(mockHtml);
    expect(episodes.length, 8);

    for (int i = 0; i < 8; i++) {
      final ep = episodes[i];
      expect(ep.episodeNumber, i + 1);
      expect(ep.title, 'Episode ${i + 1}');
      expect(ep.qualities.isNotEmpty, isTrue);
    }

    // Episode 1 checks
    expect(episodes[0].qualities.length, 5);
    expect(episodes[0].directWatchUrl, 'https://hdstream4u.com/file/xg70wuyh19tw');

    // Episode 8 checks
    expect(episodes[7].qualities.length, 5);
    expect(episodes[7].directWatchUrl, 'https://hdstream4u.com/file/zh7nsnhtcia6');
  });
}
