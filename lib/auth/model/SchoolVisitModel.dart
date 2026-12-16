import 'OverallTripDetailsModel.dart';

/// One visit to a school, taken from a trip's visit_details.
class SchoolVisitEntry {
  /// When the visit was recorded; the trip's start when the API didn't send
  /// a visit time. Null only if neither is known.
  final DateTime? at;

  /// False when [at] is the trip's start (only the date is reliable).
  final bool hasVisitTime;
  final String person;
  final String reason;
  final String remarks;
  final int tripId;

  const SchoolVisitEntry({
    required this.at,
    required this.hasVisitTime,
    this.person = '',
    this.reason = '',
    this.remarks = '',
    required this.tripId,
  });
}

/// Every visit a member made to one school in a month, for the Status
/// Report "Repeat school visits" report.
class SchoolVisitGroup {
  /// School name as first written (the same school typed with different
  /// case or spacing counts as one school).
  final String schoolName;

  /// Oldest first.
  final List<SchoolVisitEntry> visits;

  const SchoolVisitGroup({required this.schoolName, required this.visits});

  int get count => visits.length;
  bool get isRepeat => count > 1;

  /// Distinct days the school was visited on.
  int get days => visits.where((v) => v.at != null).map((v) => DateTime(v.at!.year, v.at!.month, v.at!.day)).toSet().length;

  /// Groups the visits of the trips that started in [month] by school, most
  /// visited first (then by name). Visits without a school name are skipped.
  static List<SchoolVisitGroup> forMonth(List<Overalltripdetailsmodel> trips, DateTime month) {
    final groups = <String, ({String name, List<SchoolVisitEntry> visits})>{};
    for (final t in trips) {
      final start = t.startDateTime;
      if (start == null || start.year != month.year || start.month != month.month) continue;
      for (final v in t.visit_details) {
        final name = (v.school_name ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
        if (name.isEmpty || name.toLowerCase() == 'null') continue;
        final visitAt = v.visitDateTime;
        groups.putIfAbsent(name.toLowerCase(), () => (name: name, visits: [])).visits.add(SchoolVisitEntry(
              at: visitAt ?? start,
              hasVisitTime: visitAt != null,
              person: _text(v.person_name),
              reason: _text(v.reason_of_visit),
              remarks: _text(v.remarks),
              tripId: t.trip_id,
            ));
      }
    }
    final list = [
      for (final g in groups.values)
        SchoolVisitGroup(
          schoolName: g.name,
          visits: g.visits..sort((a, b) => (a.at ?? DateTime(0)).compareTo(b.at ?? DateTime(0))),
        ),
    ];
    list.sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.schoolName.toLowerCase().compareTo(b.schoolName.toLowerCase());
    });
    return list;
  }

  static String _text(String? s) {
    final t = (s ?? '').trim();
    return t.toLowerCase() == 'null' ? '' : t;
  }
}
