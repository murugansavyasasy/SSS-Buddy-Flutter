import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:sssbuddy/auth/model/OverallTripDetailsModel.dart';
import 'package:sssbuddy/auth/model/ReportingMembersModel.dart';
import 'package:sssbuddy/auth/model/TeamKmModel.dart';
import 'package:sssbuddy/components/team_km_export_dialog.dart';
import 'package:sssbuddy/view/TeamKmPdfExporter.dart';
import 'package:sssbuddy/view/TripExcelExporter.dart';
import 'package:sssbuddy/view/team_km_report_view.dart';
import 'package:sssbuddy/viewModel/team_km_viewmodel.dart';

Overalltripdetailsmodel _trip(String start, double km) =>
    Overalltripdetailsmodel.fromJson({'trip_id': 1, 'start_time': start, 'start_latitude': '', 'start_longitude': ''})
      ..totalDistanceKm = km;

Reportingmembersmodel _member(int id, String name) =>
    Reportingmembersmodel(idmember: id, membername: name, usertype: 9);

void main() {
  test('selected and previous month are counted separately; amount = km × 3', () {
    final row = TeamKmRow.fromTrips(
      memberId: 1,
      name: 'Priya',
      month: DateTime(2026, 2),
      trips: [
        _trip('2026-02-05 09:00:00', 10.5),
        _trip('2026-02-28 18:00:00', 4.5),
        _trip('2026-01-10 09:00:00', 20), // previous month
        _trip('2026-03-01 09:00:00', 99), // next month
        _trip('2025-02-05 09:00:00', 99), // same month, other year
        _trip('', 50), // no date
      ],
    );
    expect([row.km, row.trips, row.amount], [15, 2, 45]);
    expect([row.prevKm, row.prevTrips, row.prevAmount], [20, 1, 60]);
  });

  test('January\'s previous month is December of the year before', () {
    final row = TeamKmRow.fromTrips(
      memberId: 1,
      name: 'Priya',
      month: DateTime(2026, 1),
      trips: [_trip('2025-12-31 09:00:00', 12.345)],
    );
    expect(row.prevKm, 12.35, reason: 'km rounded to 2 decimals');
    expect(row.prevAmount, 37.05, reason: 'amount is the shown km × 3');
  });

  test('every member is loaded; one failure does not stop the export', () async {
    final members = [for (var i = 1; i <= 9; i++) _member(i, 'M$i')];
    final progress = <int>[];
    final rows = await TeamKmExportViewModel.loadRows(
      members: members,
      month: DateTime(2026, 2),
      fetchTrips: (id) async {
        if (id == 4) throw Exception('timeout');
        return [_trip('2026-02-01 10:00:00', id.toDouble()), _trip('2026-03-01 10:00:00', 100)];
      },
      onProgress: progress.add,
    );
    expect(rows.map((r) => r.name), [for (var i = 1; i <= 9; i++) 'M$i'], reason: 'same order as the team list');
    expect(rows[3].error, contains('timeout'));
    expect(rows[8].km, 9);
    expect(rows[8].trips, 1);
    expect(progress.last, 9);
  });

  test('workbook: amount and previous month columns, totals row', () {
    final month = DateTime(2026, 1);
    final rows = [
      TeamKmRow.fromTrips(memberId: 1, name: 'Priya', month: month, trips: [
        _trip('2026-01-05', 12.345),
        _trip('2025-12-20', 10),
      ]),
      TeamKmRow.fromTrips(memberId: 2, name: 'Murugan', month: month, trips: [
        _trip('2026-01-07', 7.655),
        _trip('2026-01-09', 3),
      ]),
      TeamKmRow.failed(memberId: 3, name: 'Anand', error: 'Server error'),
    ];
    final excel = Excel.decodeBytes(TripExcelExporter.buildTeamKmWorkbook(month: month, rows: rows));
    final sheet = excel['Team Kilometres'];
    String cell(int c, int r) => sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r)).value.toString();
    List<String> row(int r) => [for (var c = 1; c < 6; c++) cell(c, r)];

    expect(cell(1, 1), 'January 2026');
    expect(cell(1, 2), 'December 2025');
    expect(cell(1, 3), '₹3');
    const header = 6;
    expect([for (var c = 0; c < 6; c++) cell(c, header)], [
      'S.No',
      'Member',
      'Total Km',
      'Total Amount',
      'Previous Month Km (Dec 2025)',
      'Previous Month Amount (Dec 2025)',
    ]);
    expect(row(header + 1), ['Priya', '12.35', '37.05', '10', '30']);
    expect(row(header + 2), ['Murugan', '10.66', '31.98', '0', '0']);
    expect(cell(2, header + 3), contains("Couldn't load"));
    expect(row(header + 4), ['Total', '23.01', '69.03', '10', '30']);
  });

  test('PDF: builds a multi-page landscape report for a large team', () async {
    pw.Font font(String f) => pw.Font.ttf(File('assets/Fonts/DMSans/$f').readAsBytesSync().buffer.asByteData());
    final month = DateTime(2026, 1);
    final rows = [
      for (var i = 1; i <= 70; i++)
        i == 5
            ? TeamKmRow.failed(memberId: i, name: 'Member $i', error: 'timeout')
            : TeamKmRow.fromTrips(memberId: i, name: 'Member $i', month: month, trips: [
                _trip('2026-01-05', i * 3.5),
                _trip('2025-12-20', i * 2.0),
              ]),
    ];
    final bytes = await TeamKmPdfExporter.buildTeamKmPdf(
      month: month,
      rows: rows,
      regular: font('DMSans-Regular.ttf'),
      bold: font('DMSans-Bold.ttf'),
    );
    final text = String.fromCharCodes(bytes);
    expect(text.startsWith('%PDF'), isTrue);
    expect(RegExp(r'/Type\s*/Page\b').allMatches(text).length, greaterThan(1), reason: '70 members need 2+ pages');
    final out = Platform.environment['TEAM_KM_PDF_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });

  testWidgets('dialog offers the last 12 months, current month first', (t) async {
    // Small phone: Share · Export must fit without overflow.
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const ProviderScope(
      child: MaterialApp(home: Scaffold(body: TeamKmExportDialog())),
    ));
    final now = DateTime.now();
    final thisMonth = DateFormat('MMMM yyyy').format(now);
    expect(find.text(thisMonth), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('View in app'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await t.tap(find.text(thisMonth));
    await t.pumpAndSettle();
    final lastMonth = DateFormat('MMMM yyyy').format(DateTime(now.year, now.month - 1));
    await t.tap(find.text(lastMonth).last);
    await t.pumpAndSettle();
    expect(find.text(lastMonth), findsOneWidget);

    expect(find.text('Excel'), findsOneWidget);
    await t.tap(find.text('PDF'));
    await t.pumpAndSettle();
    final seg = t.widget<SegmentedButton<TeamKmFormat>>(find.byType(SegmentedButton<TeamKmFormat>));
    expect(seg.selected, {TeamKmFormat.pdf});
  });

  testWidgets('View in app: same columns and totals as the export', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final month = DateTime(2026, 1);
    final rows = [
      TeamKmRow.fromTrips(memberId: 1, name: 'Priya', month: month, trips: [
        _trip('2026-01-05', 12.345),
        _trip('2025-12-20', 10),
      ]),
      TeamKmRow.fromTrips(memberId: 2, name: 'Murugan', month: month, trips: [_trip('2026-01-07', 1000)]),
      TeamKmRow.failed(memberId: 3, name: 'Anand', error: 'Server error'),
    ];
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(home: TeamKmReportView(month: month, rows: rows)),
    ));

    expect(find.text('January 2026'), findsOneWidget);
    expect(find.text('December 2025'), findsOneWidget);
    expect(find.text('₹3'), findsOneWidget);
    for (final h in [
      'S.No',
      'Member',
      'Total Km',
      'Total Amount',
      'Previous Month Km\n(Dec 2025)',
      'Previous Month Amount\n(Dec 2025)',
    ]) {
      expect(find.text(h), findsOneWidget, reason: h);
    }
    expect(find.text('12.35'), findsOneWidget);
    expect(find.text('₹37.05'), findsOneWidget);
    expect(find.text('₹30.00'), findsNWidgets(2), reason: 'Priya prev amount and the total');
    expect(find.text("Couldn't load"), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('1,012.35'), findsOneWidget, reason: 'total km');
    expect(find.text('₹3,037.05'), findsOneWidget, reason: 'total amount');
    expect(t.takeException(), isNull);
  });
}
