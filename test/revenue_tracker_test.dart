import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/auth/model/FinancialYearModel.dart';
import 'package:sssbuddy/auth/model/RevenueTrackerModel.dart';
import 'package:sssbuddy/core/network/DioClient.dart';
import 'package:sssbuddy/view/revenue_tracker/revenue_excel_exporter.dart';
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

/// Next year listed first and marked active (as the backend did), then the
/// year containing today.
class _YearsNextFirst extends FinancialyearDdViewmodel {
  @override
  Future<List<Financialyearmodel>> build() async {
    final now = DateTime.now();
    final y = now.month >= 4 ? now.year : now.year - 1;
    Financialyearmodel fy(int id, int start, bool active) => Financialyearmodel(
          id: id,
          label: '$start-${start + 1}',
          startDate: '$start-04-01',
          endDate: '${start + 1}-03-31',
          isActive: active,
        );
    return [fy(11, y + 1, true), fy(10, y, false)];
  }
}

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

  testWidgets('opens on the overview; month tiles open a month; budget info sheet', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(() async => RevenueTracker.fromJson(_json())));
    await tester.pumpAndSettle();

    // Overview: year totals.
    expect(find.text('Billed in 2026-2027'), findsOneWidget);
    expect(find.text('₹3,70,52,844'), findsWidgets);
    expect(find.text('−15.6%'), findsWidgets);
    expect(find.text('+42.6%'), findsWidgets);
    expect(find.text('₹1,08,81,928'), findsWidgets);
    // Stock-style chart: opens on this month; touching moves the crosshair.
    expect(find.text('Drag to explore'), findsOneWidget);
    expect(find.text('Billing · Dec 2026'), findsOneWidget);
    final chart = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_RevLinePainter');
    final box = tester.getRect(chart);
    await tester.tapAt(Offset(box.left + 10, box.center.dy)); // left edge = April
    await tester.pumpAndSettle();
    expect(find.text('Billing · Apr 2026'), findsOneWidget);
    expect(find.text('First month of the year'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('All months'), findsOneWidget);

    // Chart switches measure.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Collection'));
    await tester.pumpAndSettle();

    // Every month, section by section; December has both variances.
    expect(find.text('BILLING'), findsWidgets);
    expect(find.text('PROFORMA'), findsWidgets);
    expect(find.text('ACTIVE'), findsWidgets);
    expect(find.text('TO BE COLLECTED'), findsWidgets);
    await tester.scrollUntilVisible(find.text('₹80,35,776'), 300, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(find.text('₹80,35,776'));
    await tester.pumpAndSettle();
    expect(find.text('−10.7%'), findsOneWidget);
    expect(find.text('−88.3%'), findsOneWidget);

    // Open December.
    await tester.tap(find.text('₹80,35,776'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('₹72,64,714'), findsOneWidget);
    expect(find.text('262 invoices'), findsOneWidget);
    expect(find.text('₹90,00,000'), findsOneWidget);
    expect(find.textContaining('receipts'), findsNothing);
    expect(find.text('₹72,83,291'), findsOneWidget);

    await tester.tap(find.byTooltip('Budget history').first);
    await tester.pumpAndSettle();
    expect(find.text('Budget for Dec 2026'), findsOneWidget);
    expect(find.text('Changed 2 times.'), findsOneWidget);
    expect(find.textContaining('by Subramaniam S'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Back to the overview from the strip.
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('Billed in 2026-2027'), findsOneWidget);
  });

  test('Excel: dashboard columns, one row per month, then Total', () {
    final data = RevenueTracker.fromJson(_json());
    final zip = ZipDecoder().decodeBytes(RevenueExcelExporter.buildWorkbook(data));
    String part(String name) => utf8.decode(zip.findFile(name)!.content as List<int>);
    final sheet = part('xl/worksheets/sheet1.xml');
    part('xl/styles.xml');
    part('[Content_Types].xml');

    /// Text of a cell (inline string runs joined) or its number.
    String cell(String ref) {
      final m = RegExp('<c r="$ref"[^>]*?(?:/>|>(.*?)</c>)', dotAll: true).firstMatch(sheet);
      final body = m?.group(1) ?? '';
      final v = RegExp('<v>(.*?)</v>').firstMatch(body);
      if (v != null) return v.group(1)!;
      return RegExp('<t[^>]*>(.*?)</t>', dotAll: true).allMatches(body).map((t) => t.group(1)).join();
    }

    expect(RevenueExcelExporter.fileName(data), 'Revenue_Tracker_FY_2026-2027.xlsx');
    expect(cell('A1'), 'Revenue Tracker · FY 2026-2027');
    expect(sheet, isNot(contains('Company-wide')));
    expect([cell('B4'), cell('G4'), cell('J4')], ['BILLING', 'COLLECTION', 'PENDING']);
    expect(cell('C5'), 'ACTUAL incl. GST');
    expect([cell('B5'), cell('C6'), cell('D6'), cell('E6'), cell('F5'), cell('G5'), cell('H5'), cell('I5'), cell('J5')], [
      'BUDGET\nincl. GST', 'Proforma', 'Active', 'Total', 'VARIANCE',
      'BUDGET\nincl. GST', 'ACTUAL', 'VARIANCE', 'TO BE COLLECTED',
    ]);
    expect(sheet, contains('<mergeCell ref="B4:F4"/>'));
    expect(sheet, contains('<mergeCell ref="C5:E5"/>'));
    expect(sheet, contains('state="frozen"'));
    expect(sheet, contains('showGridLines="0"'));
    // April (row 7): no billing budget.
    expect(cell('A7'), 'Apr 2026');
    expect(cell('B7'), '—');
    // December (row 15).
    expect(cell('A15'), 'Dec 2026');
    expect(cell('B15'), '9000000');
    expect(cell('C15'), '7264714');
    expect(cell('E15'), '8035776');
    expect(double.parse(cell('F15')), closeTo(-0.107, 1e-9));
    expect(cell('J15'), '7283291');
    // Every month of the year is in the file (Apr → Mar), whichever month
    // is open in the app: the export takes the whole year's data.
    expect([for (var r = 7; r <= 18; r++) cell('A$r')], [
      'Apr 2026', 'May 2026', 'Jun 2026', 'Jul 2026', 'Aug 2026', 'Sep 2026',
      'Oct 2026', 'Nov 2026', 'Dec 2026', 'Jan 2027', 'Feb 2027', 'Mar 2027',
    ]);
    // Total (row 19).
    expect(cell('A19'), 'Total');
    expect(cell('E19'), '37052844');
    expect(double.parse(cell('I19')), closeTo(0.426, 1e-9));
    expect(cell('J19'), '10881928');
  });

  testWidgets('Excel button floats over the screen once data is loaded', (tester) async {
    await tester.pumpWidget(_app(() async => RevenueTracker.fromJson(_json())));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Download Excel'), findsOneWidget);
  });

  testWidgets('403 shows No access without Retry', (tester) async {
    await tester.pumpWidget(_app(() async => throw ApiException('Forbidden', statusCode: 403)));
    await tester.pumpAndSettle();
    expect(find.text('No access'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('opens on the financial year containing today, not the server or list default', (tester) async {
    final asked = <int?>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        financialyearProvider.overrideWith(_YearsNextFirst.new),
        revenueTrackerProvider.overrideWith((ref, fy) async {
          asked.add(fy);
          return RevenueTracker.fromJson(_json());
        }),
      ],
      child: const MaterialApp(home: RevenueTrackerView()),
    ));
    await tester.pumpAndSettle();
    expect(asked, [10]); // never null (server default) or 11 (next year)
  });
}
