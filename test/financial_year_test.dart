import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/auth/model/FinancialYearModel.dart';

Financialyearmodel _fy(int id, int start, {bool active = false, bool dates = true}) => Financialyearmodel(
      id: id,
      label: '$start-${start + 1}',
      startDate: dates ? '$start-04-01' : '',
      endDate: dates ? '${start + 1}-03-31' : '',
      isActive: active,
    );

void main() {
  // The API lists the newest first, and the active flag can point elsewhere.
  final years = [_fy(3, 2027), _fy(2, 2026), _fy(1, 2025, active: true)];

  test('picks the year whose dates contain today', () {
    expect(currentFinancialYear(years, now: DateTime(2026, 12, 11))!.id, 2);
    expect(currentFinancialYear(years, now: DateTime(2027, 3, 31))!.id, 2); // last day
    expect(currentFinancialYear(years, now: DateTime(2027, 4, 1))!.id, 3); // first day of next
  });

  test('falls back to the active year, then the label, then the first', () {
    // Today is outside every listed year → active one.
    expect(currentFinancialYear(years, now: DateTime(2030, 6, 1))!.id, 1);
    // No dates and no active flag → label for Apr–Mar of today.
    final noDates = [_fy(3, 2027, dates: false), _fy(2, 2026, dates: false)];
    expect(currentFinancialYear(noDates, now: DateTime(2027, 2, 1))!.id, 2); // Feb 2027 is in 2026-2027
    expect(currentFinancialYear(noDates, now: DateTime(2027, 5, 1))!.id, 3);
    expect(currentFinancialYear(noDates, now: DateTime(2035, 5, 1))!.id, 3); // nothing matches → first
    expect(currentFinancialYear(const []), isNull);
  });
}
