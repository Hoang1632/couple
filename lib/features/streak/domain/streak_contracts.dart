import 'package:meta/meta.dart';

/// V1.1 Personal & Couple Streak contracts and deterministic calculation rules (PDF p.11).
/// - Personal streak starts at 1 on the first day with >=1 ready photo.
/// - Multiple uploads on the same day count as 1 day only.
/// - Missing a finished day resets personal streak to 0 (active today does not break before day ends).
/// - Couple streak requires BOTH A and B to have >=1 ready photo in the same day_key;
///   opens at 3 after 3 consecutive shared days.
/// - One partner missing a day breaks ONLY the couple streak; personal streaks stay independent.

@immutable
class StreakSummary {
  const StreakSummary({
    required this.personalCurrentDays,
    required this.personalLongestDays,
    required this.couplePendingDays,
    required this.coupleCurrentDays,
    required this.coupleLongestDays,
  });

  final int personalCurrentDays;
  final int personalLongestDays;

  /// 1 or 2 while waiting to reach the 3-day activation threshold; 0 if broken or active >= 3.
  final int couplePendingDays;

  /// 0 until 3 consecutive shared days are reached; then 3, 4, 5...
  final int coupleCurrentDays;
  final int coupleLongestDays;

  bool get isCoupleStreakUnlocked => coupleCurrentDays >= 3;
}

class StreakCalculator {
  const StreakCalculator._();

  /// Computes personal & couple streak from deduplicated date-only UTC day keys.
  /// [todayKey] represents the current calendar day in the couple's stable timezone.
  static StreakSummary evaluate({
    required Set<DateTime> userADays,
    required Set<DateTime> userBDays,
    required DateTime todayKey,
  }) {
    final normToday = _dateOnly(todayKey);
    final normA = userADays.map(_dateOnly).toSet();
    final normB = userBDays.map(_dateOnly).toSet();
    final shared = normA.intersection(normB);

    final personal = _computeRun(normA, normToday);
    final coupleRaw = _computeRun(shared, normToday);

    final coupleUnlockedCurrent = coupleRaw.current >= 3 ? coupleRaw.current : 0;
    final couplePending =
        (coupleRaw.current > 0 && coupleRaw.current < 3) ? coupleRaw.current : 0;
    final coupleLongest = coupleRaw.longest >= 3 ? coupleRaw.longest : 0;

    return StreakSummary(
      personalCurrentDays: personal.current,
      personalLongestDays: personal.longest,
      couplePendingDays: couplePending,
      coupleCurrentDays: coupleUnlockedCurrent,
      coupleLongestDays: coupleLongest,
    );
  }

  static ({int current, int longest}) _computeRun(
    Set<DateTime> days,
    DateTime today,
  ) {
    if (days.isEmpty) return (current: 0, longest: 0);

    final sorted = days.toList()..sort();
    var longest = 1;
    var run = 1;
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i].difference(sorted[i - 1]).inDays == 1) {
        run++;
        if (run > longest) longest = run;
      } else {
        run = 1;
      }
    }

    // Current streak stays alive if today OR yesterday has a post (doesn't break before today ends).
    final yesterday = today.subtract(const Duration(days: 1));
    DateTime? anchor;
    if (days.contains(today)) {
      anchor = today;
    } else if (days.contains(yesterday)) {
      anchor = yesterday;
    }
    if (anchor == null) return (current: 0, longest: longest);

    var current = 0;
    var cursor = anchor;
    while (days.contains(cursor)) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return (current: current, longest: longest);
  }

  static DateTime _dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
}

/// Repository interface to be backed by server-side `daily_posts` & `couple_days` in G4.
abstract class StreakRepository {
  Future<StreakSummary> getStreak({required String coupleId});
}
