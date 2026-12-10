import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/auth/model/OverallTripDetailsModel.dart';
import 'package:sssbuddy/auth/model/SchoolVisitModel.dart';
import 'package:sssbuddy/view/school_visits_report_view.dart';

Overalltripdetailsmodel _trip(int id, String start, List<Map<String, dynamic>> visits) =>
    Overalltripdetailsmodel.fromJson({
      'trip_id': id,
      'start_time': start,
      'start_latitude': '',
      'start_longitude': '',
      'visit_details': visits,
    });

Map<String, dynamic> _visit(String school, {String? time, String reason = '', String remarks = '', String? person}) => {
      'school_name': school,
      'reason_of_visit': reason,
      'remarks': remarks,
      'person_name': ?person,
      'visit_time': ?time,
    };

final _trips = [
  _trip(1, '2026-11-03 09:00:00', [
    _visit('St. Mary School', time: '2026-11-03 10:30:00', reason: 'Demo', remarks: 'Principal busy', person: 'Ravi'),
    _visit('Green Valley', reason: 'Intro'),
  ]),
  _trip(2, '2026-11-10 09:00:00', [
    _visit('st. mary  school ', time: '2026-11-10 11:00:00', reason: 'Follow-up', remarks: 'Asked for quote'),
    _visit('St. Mary School', time: '2026-11-10 16:00:00', reason: 'Quote', remarks: ''),
    _visit('', reason: 'no school'),
  ]),
  _trip(3, '2026-11-20 09:00:00', [_visit('Green Valley', reason: 'Payment')]),
  _trip(4, '2026-10-30 09:00:00', [_visit('St. Mary School', reason: 'Last month')]),
  _trip(5, '2026-11-21 09:00:00', [_visit('Bright Future')]),
];

void main() {
  test('groups the month\'s visits by school, most visited first', () {
    final groups = SchoolVisitGroup.forMonth(_trips, DateTime(2026, 11));
    expect(groups.map((g) => (g.schoolName, g.count)), [
      ('St. Mary School', 3), // case / spacing differences are the same school
      ('Green Valley', 2),
      ('Bright Future', 1),
    ], reason: 'October visit and the visit with no school name are left out');

    final mary = groups.first;
    expect(mary.days, 2, reason: '3 visits on 2 different days');
    expect(mary.visits.map((v) => v.reason), ['Demo', 'Follow-up', 'Quote'], reason: 'oldest first');
    expect(mary.visits.first.person, 'Ravi');
    expect(mary.visits.first.remarks, 'Principal busy');
    expect(mary.visits.first.hasVisitTime, isTrue);
  });

  test('a visit without its own time uses the trip\'s date', () {
    final green = SchoolVisitGroup.forMonth(_trips, DateTime(2026, 11))[1];
    expect(green.visits.first.hasVisitTime, isFalse);
    expect(green.visits.first.at, DateTime(2026, 11, 3, 9));
    expect(green.visits.last.at!.day, 20);
  });

  testWidgets('report: repeated schools with each visit\'s reason and remarks', (t) async {
    t.view.physicalSize = const Size(360, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: SchoolVisitsReportView(
        memberName: 'Priya',
        month: DateTime(2026, 11),
        groups: SchoolVisitGroup.forMonth(_trips, DateTime(2026, 11)),
      ),
    ));

    expect(find.text('Repeated (2)'), findsOneWidget);
    expect(find.text('All schools (3)'), findsOneWidget);
    expect(find.text('St. Mary School'), findsOneWidget);
    expect(find.text('3 visits'), findsOneWidget);
    expect(find.text('on 2 different days'), findsNWidgets(2), reason: 'St. Mary and Green Valley');
    expect(find.textContaining('Principal busy', findRichText: true), findsOneWidget);
    expect(find.textContaining('Asked for quote', findRichText: true), findsOneWidget);
    expect(find.text('Bright Future'), findsNothing, reason: 'visited once: only under All schools');
    expect(t.takeException(), isNull);

    await t.tap(find.text('All schools (3)'));
    await t.pumpAndSettle();
    expect(find.text('Bright Future'), findsOneWidget);
    expect(find.text('1 visit'), findsOneWidget);
  });

  testWidgets('no repeats: opens on all schools', (t) async {
    await t.pumpWidget(MaterialApp(
      home: SchoolVisitsReportView(
        memberName: 'Priya',
        month: DateTime(2026, 11),
        groups: SchoolVisitGroup.forMonth([_trips.last], DateTime(2026, 11)),
      ),
    ));
    expect(find.text('Bright Future'), findsOneWidget);
  });
}
