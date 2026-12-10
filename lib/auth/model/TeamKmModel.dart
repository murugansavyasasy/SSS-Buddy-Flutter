import 'OverallTripDetailsModel.dart';

/// One team member's kilometres for a month and the month before it, for
/// the team export in Status Report. Uses the same per-trip km Status
/// Report shows.
class TeamKmRow {
  /// Amount paid per km: Total Amount = Total Km × this.
  static const double ratePerKm = 3;

  final int memberId;
  final String name;
  final double km;
  final int trips;

  /// The month before the selected one.
  final double prevKm;
  final int prevTrips;

  /// Set when this member's trips couldn't be loaded.
  final String? error;

  const TeamKmRow({
    required this.memberId,
    required this.name,
    this.km = 0,
    this.trips = 0,
    this.prevKm = 0,
    this.prevTrips = 0,
    this.error,
  });

  /// Totals the trips that started in [month] and in the month before it.
  factory TeamKmRow.fromTrips({
    required int memberId,
    required String name,
    required List<Overalltripdetailsmodel> trips,
    required DateTime month,
  }) {
    final prev = previousMonth(month);
    var km = 0.0, prevKm = 0.0;
    var count = 0, prevCount = 0;
    for (final t in trips) {
      final d = t.startDateTime;
      if (d == null) continue;
      if (d.year == month.year && d.month == month.month) {
        km += t.totalDistanceKm;
        count++;
      } else if (d.year == prev.year && d.month == prev.month) {
        prevKm += t.totalDistanceKm;
        prevCount++;
      }
    }
    return TeamKmRow(
      memberId: memberId,
      name: name,
      km: round2(km),
      trips: count,
      prevKm: round2(prevKm),
      prevTrips: prevCount,
    );
  }

  /// First day of the month before [month] (January → previous December).
  static DateTime previousMonth(DateTime month) => DateTime(month.year, month.month - 1);

  /// Km are rounded to 2 decimals first, so Amount = the km shown × rate.
  static double round2(double v) => (v * 100).roundToDouble() / 100;

  double get amount => round2(km * ratePerKm);
  double get prevAmount => round2(prevKm * ratePerKm);

  factory TeamKmRow.failed({required int memberId, required String name, required String error}) =>
      TeamKmRow(memberId: memberId, name: name, error: error);
}

/// Sum of every loaded member's row (failed rows are skipped).
class TeamKmTotals {
  final int trips;
  final double km;
  final double amount;
  final double prevKm;
  final double prevAmount;

  const TeamKmTotals({this.trips = 0, this.km = 0, this.amount = 0, this.prevKm = 0, this.prevAmount = 0});

  factory TeamKmTotals.of(List<TeamKmRow> rows) {
    final ok = rows.where((r) => r.error == null);
    double sum(double Function(TeamKmRow) f) => TeamKmRow.round2(ok.fold(0.0, (a, r) => a + f(r)));
    return TeamKmTotals(
      trips: ok.fold(0, (a, r) => a + r.trips),
      km: sum((r) => r.km),
      amount: sum((r) => r.amount),
      prevKm: sum((r) => r.prevKm),
      prevAmount: sum((r) => r.prevAmount),
    );
  }
}
