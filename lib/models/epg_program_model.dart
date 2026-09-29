class EpgProgramModel {
  final String id;
  final String title;
  final String description;
  final String category;
  final DateTime startTime;
  final DateTime endTime;

  const EpgProgramModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.startTime,
    required this.endTime,
  });

  /// Check if program is currently live
  bool get isLive {
    final now = DateTime.now();
    return (now.isAfter(startTime) || now.isAtSameMomentAs(startTime)) && now.isBefore(endTime);
  }

  /// Check if program has ended
  bool get isPast {
    return DateTime.now().isAfter(endTime);
  }

  /// Live progress percentage (0.0 to 1.0)
  double get progress {
    final now = DateTime.now();
    if (now.isBefore(startTime)) return 0.0;
    if (now.isAfter(endTime)) return 1.0;
    final totalMs = endTime.difference(startTime).inMilliseconds;
    if (totalMs <= 0) return 0.0;
    final elapsedMs = now.difference(startTime).inMilliseconds;
    return (elapsedMs / totalMs).clamp(0.0, 1.0);
  }

  /// Minutes remaining in the live show
  int get minutesRemaining {
    final now = DateTime.now();
    if (now.isAfter(endTime)) return 0;
    return endTime.difference(now).inMinutes;
  }
}
