import 'package:meta/meta.dart';

/// V1.1 Memory Recap contracts & calendar-month rule engine (G4 milestone).
/// Rules (PDF p.10):
/// - 4 milestones per year: 3, 6, 9, 12 calendar months from anniversary date.
/// - Calendar month addition with end-of-month clamping (e.g. Jan 31 + 3m -> Apr 30),
///   NOT fixed 90-day chunks.
/// - Half-open interval [periodStart, periodEnd).
/// - Reference-only items (`mediaId`); NEVER duplicate photo blobs.

@immutable
class RecapPeriod {
  const RecapPeriod({
    required this.milestoneMonths,
    required this.anchorVersion,
    required this.periodStart,
    required this.periodEnd,
    required this.isAnnualSummaryOption,
  });

  final int milestoneMonths;
  final int anchorVersion;
  final DateTime periodStart;
  final DateTime periodEnd;
  final bool isAnnualSummaryOption;
}

@immutable
class RecapItemRef {
  const RecapItemRef({
    required this.recapId,
    required this.mediaId,
    required this.position,
  });

  final String recapId;
  final String mediaId;
  final int position;
}

@immutable
class Recap {
  const Recap({
    required this.id,
    required this.albumId,
    required this.anchorVersion,
    required this.milestoneIndex,
    required this.periodStart,
    required this.periodEnd,
    required this.itemRefs,
  });

  final String id;
  final String albumId;
  final int anchorVersion;
  final int milestoneIndex;
  final DateTime periodStart;
  final DateTime periodEnd;
  final List<RecapItemRef> itemRefs;
}

class RecapCalendarCalculator {
  const RecapCalendarCalculator._();

  /// Adds [months] calendar months to [anchorDate] (date-only in couple timezone)
  /// while clamping day-of-month to the last valid day of the target month.
  static DateTime addCalendarMonths(DateTime anchorDate, int months) {
    final totalMonths = (anchorDate.year * 12 + (anchorDate.month - 1)) + months;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final maxDay = _daysInMonth(targetYear, targetMonth);
    final clampedDay = anchorDate.day > maxDay ? maxDay : anchorDate.day;
    return DateTime.utc(targetYear, targetMonth, clampedDay);
  }

  /// Returns the 4 quarterly recap periods (3, 6, 9, 12 months) for year [yearIndex] (1-based).
  static List<RecapPeriod> buildYearMilestones({
    required DateTime anniversaryDate,
    required int anchorVersion,
    int yearIndex = 1,
  }) {
    final baseMonths = (yearIndex - 1) * 12;
    const quarters = <int>[3, 6, 9, 12];
    final result = <RecapPeriod>[];
    for (final q in quarters) {
      final start = addCalendarMonths(anniversaryDate, baseMonths + q - 3);
      final end = addCalendarMonths(anniversaryDate, baseMonths + q);
      result.add(
        RecapPeriod(
          milestoneMonths: baseMonths + q,
          anchorVersion: anchorVersion,
          periodStart: start,
          periodEnd: end,
          isAnnualSummaryOption: q == 12,
        ),
      );
    }
    return result;
  }

  static int _daysInMonth(int year, int month) {
    final nextMonth =
        month == 12 ? DateTime.utc(year + 1, 1, 1) : DateTime.utc(year, month + 1, 1);
    return nextMonth.subtract(const Duration(days: 1)).day;
  }
}

/// Repository interface to be backed by PostgreSQL + worker scheduler in G4.
abstract class RecapRepository {
  Future<List<Recap>> listRecaps({required String albumId});
}
