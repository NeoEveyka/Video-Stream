import '../models/channel_model.dart';
import '../models/epg_program_model.dart';

class EpgService {
  /// Generates a full 24-hour EPG schedule for any channel for the current day
  static List<EpgProgramModel> getFullDaySchedule(ChannelModel channel) {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day, 0, 0);

    final genre = channel.genre;
    final channelName = channel.name;

    final List<_EpgTemplate> templates = _getTemplatesForGenre(genre, channelName);

    final List<EpgProgramModel> schedule = [];

    for (int i = 0; i < templates.length; i++) {
      final t = templates[i];
      final startTime = startOfDay.add(Duration(hours: t.startHour, minutes: t.startMinute));
      final endTime = startOfDay.add(Duration(hours: t.endHour, minutes: t.endMinute));

      schedule.add(
        EpgProgramModel(
          id: '${channel.tvgId}_${t.startHour}_${t.startMinute}',
          title: t.title,
          description: t.description,
          category: genre,
          startTime: startTime,
          endTime: endTime,
        ),
      );
    }

    return schedule;
  }

  /// Returns the program currently airing on the channel
  static EpgProgramModel getCurrentProgram(ChannelModel channel) {
    final schedule = getFullDaySchedule(channel);
    final now = DateTime.now();

    for (final program in schedule) {
      if (program.isLive) {
        return program;
      }
    }

    // Fallback if exact match boundary missed
    if (schedule.isNotEmpty) {
      return schedule.first;
    }

    return EpgProgramModel(
      id: 'live_now',
      title: 'Live TV Broadcast',
      description: 'Continuous 24x7 live streaming broadcast',
      category: channel.genre,
      startTime: now.subtract(const Duration(minutes: 30)),
      endTime: now.add(const Duration(minutes: 30)),
    );
  }

  /// Returns the next program scheduled to air
  static EpgProgramModel? getNextProgram(ChannelModel channel) {
    final schedule = getFullDaySchedule(channel);

    for (int i = 0; i < schedule.length; i++) {
      if (schedule[i].isLive) {
        if (i + 1 < schedule.length) {
          return schedule[i + 1];
        } else {
          // Wrap around to first show of tomorrow
          final first = schedule.first;
          return EpgProgramModel(
            id: '${first.id}_next',
            title: first.title,
            description: first.description,
            category: first.category,
            startTime: first.startTime.add(const Duration(days: 1)),
            endTime: first.endTime.add(const Duration(days: 1)),
          );
        }
      }
    }

    return null;
  }

  static List<_EpgTemplate> _getTemplatesForGenre(String genre, String channelName) {
    switch (genre) {
      case 'News':
        return [
          _EpgTemplate(0, 0, 6, 0, 'Non-Stop Night Bulletin', 'Overnight top national and international news headlines.'),
          _EpgTemplate(6, 0, 8, 0, 'Morning Breakfast News', 'Start your day with instant news updates, weather, and headlines.'),
          _EpgTemplate(8, 0, 9, 30, 'Super Fast 100 News', '100 rapid headlines covering political, sports, and world events.'),
          _EpgTemplate(9, 30, 11, 30, 'Morning Newsroom & Markets', 'Business news, stock market updates, and live ground reports.'),
          _EpgTemplate(11, 30, 13, 30, 'National Bulletin @ 12', 'Comprehensive afternoon news coverage and in-depth analysis.'),
          _EpgTemplate(13, 30, 15, 30, 'City Desk & Regional News', 'Local state news, community stories, and regional highlights.'),
          _EpgTemplate(15, 30, 17, 30, 'The Debate Hour', 'Panel discussions on current affairs and hot political topics.'),
          _EpgTemplate(17, 30, 19, 30, 'Top 50 Headlines', 'Evening news roundup of major stories across the country.'),
          _EpgTemplate(19, 30, 21, 0, 'Prime Time News @ 8 & 9', 'The flagship evening news bulletin with exclusive investigations.'),
          _EpgTemplate(21, 0, 22, 30, 'Mega Debate Live', 'Hard-hitting debates with political analysts and experts.'),
          _EpgTemplate(22, 30, 24, 0, 'Late Night News Wrap', 'Final wrap-up of the day\'s major events and tomorrow\'s headlines.'),
        ];

      case 'Music':
        return [
          _EpgTemplate(0, 0, 6, 0, 'Insomnia Beats Non-Stop', 'Chill night tunes and non-stop background melodies.'),
          _EpgTemplate(6, 0, 9, 0, 'Morning Ragas & Bhakti Beats', 'Soothing morning songs to start your day with positive energy.'),
          _EpgTemplate(9, 0, 12, 0, 'Top 20 Superhit Chartbusters', 'The week\'s top trending music videos and chart toppers.'),
          _EpgTemplate(12, 0, 15, 0, 'Bollywood Party Hits', 'High-energy party tracks and dance anthems.'),
          _EpgTemplate(15, 0, 18, 0, 'Retro Classics & Melodies', 'Timeless evergreen golden hits from classic eras.'),
          _EpgTemplate(18, 0, 21, 0, 'Trending Hits & New Releases', 'Brand new music video drops and viral tracks.'),
          _EpgTemplate(21, 0, 24, 0, 'Late Night Acoustic Sessions', 'Romantic hits, soft acoustic tracks, and midnight melodies.'),
        ];

      case 'Movies':
        return [
          _EpgTemplate(0, 0, 6, 0, 'Midnight Movie Special', 'Overnight thriller and cult cinema feature.'),
          _EpgTemplate(6, 0, 9, 0, 'Early Morning Comedy Film', 'Lighthearted comedy blockbuster to start your morning with laughs.'),
          _EpgTemplate(9, 0, 12, 0, 'Family Drama Showcase', 'Heartwarming family entertainer featuring top cinema stars.'),
          _EpgTemplate(12, 0, 15, 0, 'Afternoon Matinee Superhit', 'Blockbuster action and drama movie showcase.'),
          _EpgTemplate(15, 0, 18, 0, 'Action Thriller Premiere', 'Adrenaline-packed action and suspense cinema.'),
          _EpgTemplate(18, 0, 21, 0, 'Prime Time Blockbuster', 'The biggest movie of the evening with star-studded cast.'),
          _EpgTemplate(21, 0, 24, 0, 'Superhit Night Cinema', 'Late night blockbuster entertainment.'),
        ];

      case 'Sports':
        return [
          _EpgTemplate(0, 0, 6, 0, 'Night Sports Rewind', 'Replay of international league matches and highlights.'),
          _EpgTemplate(6, 0, 9, 0, 'Morning Sports Desk', 'Sports news, match previews, and player interviews.'),
          _EpgTemplate(9, 0, 12, 0, 'Classic Match Replay', 'Relive iconic historic matches and legendary sporting moments.'),
          _EpgTemplate(12, 0, 15, 0, 'Live Match Studio Preview', 'Expert panel discussions and pre-match analysis.'),
          _EpgTemplate(15, 0, 19, 0, 'Live Sports Broadcast', 'Live match coverage, action commentary, and live scores.'),
          _EpgTemplate(19, 0, 22, 0, 'Prime Time Sports Special', 'Live evening match or tournament highlights.'),
          _EpgTemplate(22, 0, 24, 0, 'Post Match Review & Analysis', 'Detailed match statistics, highlights, and expert verdict.'),
        ];

      case 'Religious':
        return [
          _EpgTemplate(0, 0, 6, 0, 'Midnight Chants & Meditation', 'Peaceful devotional chants and spiritual meditation.'),
          _EpgTemplate(6, 0, 8, 30, 'Morning Live Aarti & Prayers', 'Live morning prayers from holy temples.'),
          _EpgTemplate(8, 30, 11, 30, 'Spiritual Pravachan & Discourse', 'Inspirational lectures by revered spiritual gurus.'),
          _EpgTemplate(11, 30, 14, 0, 'Bhakti Sangeet & Kirtan', 'Devotional songs, bhajans, and temple kirtan.'),
          _EpgTemplate(14, 0, 17, 0, 'Holy Temple Live Darshan', 'Live feeds and rituals from famous pilgrimage sites.'),
          _EpgTemplate(17, 0, 20, 0, 'Evening Sandhya Aarti Live', 'Live evening temple rituals and devotional prayers.'),
          _EpgTemplate(20, 0, 24, 0, 'Bhajan Sandhya & Kathas', 'Evening devotional music and holy scriptures readings.'),
        ];

      case 'Kids':
        return [
          _EpgTemplate(0, 0, 6, 0, 'Night Animation Tales', 'Bedtime cartoons and gentle lullaby animation.'),
          _EpgTemplate(6, 0, 9, 0, 'Cartoon Breakfast Club', 'Fun morning cartoons and kid-friendly animated series.'),
          _EpgTemplate(9, 0, 12, 0, 'Superheroes & Action Cartoons', 'Exciting superhero animated adventures.'),
          _EpgTemplate(12, 0, 15, 0, 'Kids Fun Learning Express', 'Educational animation, science fun, and creative tales.'),
          _EpgTemplate(15, 0, 18, 0, 'Afternoon Cartoon Marathon', 'Non-stop episodes of popular cartoon shows.'),
          _EpgTemplate(18, 0, 21, 0, 'Prime Time Animated Movie', 'Full-length animated feature movie for kids and family.'),
          _EpgTemplate(21, 0, 24, 0, 'Bedtime Animated Stories', 'Calming bedtime cartoon stories.'),
        ];

      default:
        return [
          _EpgTemplate(0, 0, 6, 0, 'Night Digest Broadcast', 'Overnight entertainment and news roundup.'),
          _EpgTemplate(6, 0, 9, 0, 'Morning Life & Fitness Show', 'Morning wellness, health tips, and lifestyle updates.'),
          _EpgTemplate(9, 0, 12, 0, 'Daily Soap Special', 'Popular drama serials and daytime shows.'),
          _EpgTemplate(12, 0, 15, 0, 'Afternoon Variety Show', 'Talk shows, celebrity interviews, and lifestyle series.'),
          _EpgTemplate(15, 0, 18, 0, 'Comedy Circus & Reality Fun', 'Hit comedy shows and reality TV moments.'),
          _EpgTemplate(18, 0, 21, 0, 'Prime Time Drama Showcase', 'The station\'s top flagship drama series.'),
          _EpgTemplate(21, 0, 24, 0, 'Grand Reality Show Live', 'Evening reality TV competition and entertainment.'),
        ];
    }
  }
}

class _EpgTemplate {
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;
  final String title;
  final String description;

  _EpgTemplate(
    this.startHour,
    this.startMinute,
    this.endHour,
    this.endMinute,
    this.title,
    this.description,
  );
}
