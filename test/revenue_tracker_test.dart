import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/auth/model/FinancialYearModel.dart';
import 'package:sssbuddy/auth/model/RevenueTrackerModel.dart';
import 'package:sssbuddy/core/network/DioClient.dart';
import 'package:sssbuddy/view/revenue_tracker/revenue_tracker_view.dart';
import 'package:sssbuddy/viewModel/financialyear_dd_viewmodel.dart';
import 'package:sssbuddy/viewModel/revenue_tracker_viewmodel.dart';

class _Years extends FinancialyearDdViewmodel {
  @override
  Future<List<Financialyearmodel>> build() async => [
        Financialyearmodel(id: 10, label: '2026-2027', startDate: '2026-04-01', endDate: '2027-03-31', isActive: true),
      ];
}

const _months = [
  '2026-04', '2026-05', '2026-06', '2026-07', '2026-08', '2026-09',
  '2026-10', '2026-11', '2026-12', '2027-01', '2027-02', '2027-03',
];

Map<String, dynamic> _row(int i) {
  final dec = i == 8;
  return {
    'month': '${_months[i]}-01',
    'monthLabel': ['Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', 'Jan', 'Feb', 'Mar'][i] +
        (i < 9 ? ' 2026' : ' 2027'),
    'budgetBilling': dec ? 9000000 : (i == 7 ? 4000000 : null),
    'actualBilling': dec
        ? {'proforma': 7264714, 'active': 771062, 'total': 8035776, 'proformaCount': 262, 'activeCount': 33}
        : {'proforma': i < 9 ? 3000000 : 0, 'active': i < 9 ? 1000000 : 0, 'total': i < 9 ? 4000000 : 0, 'proformaCount': 10, 'activeCount': 4},
    'billingVariancePct': dec ? -10.7 : (i == 7 ? 0 : null),
    'budgetCollection': dec ? 6000000 : null,
    'actualCollection': dec ? 701199 : (i < 9 ? 2500000 : 0),
    'receiptCount': dec ? 27 : 20,
    'collectionVariancePct': dec ? -88.3 : null,
    'pendingToCollect': dec ? 7283291 : (i < 9 ? 1000000 : 0),
    'budgetUpdatedAt': dec ? '2026-12-10T06:08:04.123Z' : null,
    'budgetUpdatedByName': dec ? 'Subramaniam S' : null,
    'editCount': dec ? 2 : 0,
  };
}

Map<String, dynamic> _json() => {
      'financialYear': {'id': 10, 'label': '2026-2027', 'startDate': '2026-04-01', 'endDate': '2027-03-31'},
      'currentMonth': '2026-12-01',
      'canEditBudget': false,
      'rows': [for (var i = 0; i < 12; i++) _row(i)],
      'totals': {
        'budgetBilling': 1000000,
        'actualBilling': {'proforma': 10740266, 'active': 26312578, 'total': 37052844},
        'billingVariancePct': -15.6,
        'budgetCollection': 5500000,
        'actualCollection': 28009773,
        'collectionVariancePct': 42.6,
        'pendingToCollect': 10881928,
      },
    };

Widget _app(Future<RevenueTracker> Function() load) => ProviderScope(
      overrides: [
        financialyearProvider.overrideWith(_Years.new),
        revenueTrackerProvider.overrideWith((ref, fy) => load()),
      ],
      child: const MaterialApp(home: RevenueTrackerView()),
    );

void main() {
  test('parses the revenue tracker; budgets and variances stay null when missing', () {
    final d = RevenueTracker.fromJson(_json());
    expect(d.financialYear.label, '2026-2027');
    expect(d.rows.length, 12);
    expect(d.currentIndex, 8);
    expect(d.isFuture(9), isTrue);
    final dec = d.rows[8];
    expect(dec.actualBilling.total, 8035776);
    expect(dec.actualBilling.proformaCount, 262);
    expect(dec.billingVariancePct, -10.7);
    expect(dec.editCount, 2);
    expect(dec.budgetUpdatedByName, 'Subramaniam S');
    expect(d.rows[0].budgetBilling, isNull);
    expect(d.rows[0].billingVariancePct, isNull);
    expect(d.rows[7].billingVariancePct, 0);
    expect(d.totals.actualFor(RevenueSection.billing), 37052844);
    expect(d.totals.budgetFor(RevenueSection.pending), isNull);
    expect(RevenueTracker.fromJson({'currentMonth': null, 'rows': []}).currentIndex, -1);
  });

  test('variance text', () {
    expect(formatVariance(null), '—');
    expect(formatVariance(-10.7), '−10.7%');
    expect(formatVariance(42.6), '+42.6%');
    expect(formatVariance(4.0), '+4%');
    expect(formatVariance(0), '0%');
    expect(formatVariance(-0.04), '0%');
  });

  testWidgets('three separate sections; this month highlighted; budget info sheet', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(() async => RevenueTracker.fromJson(_json())));
    await tester.pumpAndSettle();

    // Billing (default)
    expect(find.text('Billed · 2026-2027'), findsOneWidget);
    expect(find.text('₹3,70,52,844'), findsOneWidget);
    expect(find.text('−15.6%'), findsOneWidget);
    // Scrolled to this month on open.
    expect(find.text('THIS MONTH'), findsOneWidget);
    expect(find.text('−10.7%'), findsOneWidget);
    expect(find.textContaining('Proforma ₹72.6L (262)'), findsOneWidget);

    await tester.tap(find.byTooltip('Budget history'));
    await tester.pumpAndSettle();
    expect(find.text('Budget for Dec 2026'), findsOneWidget);
    expect(find.text('Changed 2 times.'), findsOneWidget);
    expect(find.textContaining('by Subramaniam S'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Collection
    await tester.tap(find.text('Collection'));
    await tester.pumpAndSettle();
    expect(find.text('Collected · 2026-2027'), findsOneWidget);
    expect(find.text('+42.6%'), findsOneWidget);
    expect(find.text('27 receipts'), findsOneWidget);

    // Pending: no budget, no variance.
    await tester.tap(find.text('Pending'));
    await tester.pumpAndSettle();
    expect(find.text('Pending to collect · 2026-2027'), findsOneWidget);
    expect(find.text('₹1,08,81,928'), findsOneWidget);
    expect(find.text('Variance'), findsNothing);
    expect(find.text('Unpaid today on invoices raised in Dec 2026'), findsOneWidget);
  });

  testWidgets('403 shows No access without Retry', (tester) async {
    await tester.pumpWidget(_app(() async => throw ApiException('Forbidden', statusCode: 403)));
    await tester.pumpAndSettle();
    expect(find.text('No access'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
}
