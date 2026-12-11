import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/auth/model/CollectionsMonthwiseModel.dart';
import 'package:sssbuddy/auth/model/LeaderboardModel.dart';
import 'package:sssbuddy/view/collections/collections_view.dart';
import 'package:sssbuddy/view/collections/widget/collections_leaderboard.dart';
import 'package:sssbuddy/view/collections/widget/collections_widgets.dart' show shortName;
import 'package:sssbuddy/viewModel/collections_viewmodel.dart';

const _monthKeys = [
  '2026-04-01', '2026-05-01', '2026-06-01', '2026-07-01', '2026-08-01', '2026-09-01',
  '2026-10-01', '2026-11-01', '2026-12-01', '2027-01-01', '2027-02-01', '2027-03-01',
];

Map<String, dynamic> person(int? id, String name, List<num> amounts, {bool me = false}) => {
      'id': id,
      'name': name,
      'roleName': 'Sales Executive',
      'isMe': me,
      'total': amounts.fold<num>(0, (a, b) => a + b),
      'receiptCount': amounts.where((a) => a > 0).length,
      'months': [
        for (var i = 0; i < 12; i++)
          {'month': _monthKeys[i], 'amount': i < amounts.length ? amounts[i] : 0, 'receiptCount': i < amounts.length && amounts[i] > 0 ? 1 : 0},
      ],
    };

/// Current month December (index 8).
CollectionsMonthwise sample() => CollectionsMonthwise.fromJson({
      'financialYear': {'id': 10, 'label': '2026-2027', 'startDate': '2026-04-01', 'endDate': '2027-03-31'},
      'scope': 'team',
      'accountManagerId': null,
      'currentMonth': '2026-12-01',
      'months': [for (final k in _monthKeys) {'month': k, 'amount': 0, 'receiptCount': 0}],
      'total': {'amount': 0, 'receiptCount': 0},
      'byAccountManager': [
        //                Apr May Jun Jul Aug Sep Oct  Nov  Dec
        person(6, 'Venkataravi C R', [900, 0, 0, 0, 0, 0, 100, 500, 50], me: true),
        person(27, 'Avinash Chavan', [0, 0, 0, 0, 0, 0, 400, 100, 300]),
        person(31, 'Bala Murugan', [0, 0, 0, 0, 0, 0, 0, 0, 300]),
        person(null, '', [5000, 0, 0, 0, 0, 0, 0, 0, 9000]),
      ],
    });

void main() {
  test('ties share a rank and rank change is computed', () {
    LbEntry e(String id, double amount, {int? prev}) =>
        LbEntry(member: LbMember(id: id, name: 'Person $id'), isMe: false, amount: amount, previousRank: prev);
    final ranked = rankEntries([e('a', 10, prev: 1), e('b', 15, prev: 3), e('c', 15), e('d', 5)]);
    expect(ranked.map((r) => r.rank), [1, 1, 3, 4]);
    expect(ranked.firstWhere((r) => r.entry.member.id == 'b').rankChange, 2);
    expect(ranked.firstWhere((r) => r.entry.member.id == 'a').rankChange, -2);
  });

  test('period ranges: this month, quarter so far, year so far, and the one before', () {
    expect(lbRange(LbPeriod.month, 8), (from: 8, to: 8));
    expect(lbRange(LbPeriod.month, 8, previous: true), (from: 7, to: 7));
    expect(lbRange(LbPeriod.month, 0, previous: true), isNull);
    expect(lbRange(LbPeriod.quarter, 8), (from: 6, to: 8)); // Oct–Dec
    expect(lbRange(LbPeriod.quarter, 7), (from: 6, to: 7)); // Oct–Nov so far
    expect(lbRange(LbPeriod.quarter, 8, previous: true), (from: 3, to: 5)); // Jul–Sep
    expect(lbRange(LbPeriod.quarter, 2, previous: true), isNull);
    expect(lbRange(LbPeriod.year, 8), (from: 0, to: 8));
    expect(lbRange(LbPeriod.year, 8, previous: true), isNull);
  });

  test('leaderboard from month-wise collections', () {
    final data = sample();

    // This month (Dec): Avinash 300 = Bala 300 > me 50. Unassigned left out.
    final month = rankEntries(leaderboardFrom(data, LbPeriod.month));
    expect(month.length, 3);
    expect([for (final r in month) (r.entry.member.name, r.rank, r.entry.amount)], [
      ('Avinash Chavan', 1, 300),
      ('Bala Murugan', 1, 300),
      ('Venkataravi C R', 3, 50),
    ]);
    // Last month (Nov) I was #1, Avinash #2; Bala collected nothing (no rank).
    final me = month.firstWhere((r) => r.entry.isMe);
    expect(me.entry.previousRank, 1);
    expect(me.rankChange, -2);
    expect(month.firstWhere((r) => r.entry.member.id == '31').rankChange, isNull);

    // Quarter (Oct–Dec): Avinash 800 > me 650 > Bala 300.
    final quarter = rankEntries(leaderboardFrom(data, LbPeriod.quarter));
    expect([for (final r in quarter) r.entry.member.id], ['27', '6', '31']);
    expect(quarter.first.entry.receipts, 3);

    // Year so far: me 1550 first, no previous period.
    final year = rankEntries(leaderboardFrom(data, LbPeriod.year));
    expect(year.first.entry.isMe, isTrue);
    expect(year.first.entry.amount, 1550);
    expect(year.first.rankChange, isNull);
  });

  test('period caption shows the real months', () {
    final d = sample();
    expect(lbRangeLabel(d, LbPeriod.month), 'Dec 2026');
    expect(lbRangeLabel(d, LbPeriod.quarter), 'Oct – Dec 2026');
    expect(lbRangeLabel(d, LbPeriod.year), 'Apr – Dec 2026');
  });

  testWidgets('leaderboard tab: every period on a phone without overflow; tap opens the person', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final calls = <CollectionsQuery>[];

    await tester.pumpWidget(ProviderScope(
      overrides: [
        collectionsMonthwiseProvider.overrideWith((ref, q) async {
          calls.add(q);
          return sample();
        }),
      ],
      child: const MaterialApp(home: CollectionsView(args: CollectionsArgs(tab: CollectionsTab.leaderboard))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Collections'), findsOneWidget);
    expect(find.textContaining('Your rank'), findsOneWidget);
    expect(find.text('No account manager'), findsNothing);
    expect(find.textContaining('Dec 2026 · ranked by money collected'), findsOneWidget);

    for (final p in LbPeriod.values) {
      await tester.tap(find.text(p.label));
      await tester.pumpAndSettle();
    }
    // My rank is a floating pill; tapping it expands the details.
    expect(find.textContaining("You're leading"), findsNothing);
    await tester.tap(find.byKey(const ValueKey('my-rank-pill')));
    await tester.pumpAndSettle();
    expect(find.textContaining("You're leading"), findsOneWidget); // Year
    expect(find.text('Share of total'), findsOneWidget);
    expect(find.text('See my month by month'), findsOneWidget);
    // Collapse again.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Share of total'), findsNothing);
    // Ranks 1, 2 and 3 are in the list too (not only on the podium).
    expect(find.text('Rankings'), findsOneWidget);
    for (final n in ['1', '2', '3']) {
      expect(find.text(n), findsWidgets);
    }

    // Tap Avinash on the podium → Overview narrowed to him.
    await tester.tap(find.bySemanticsLabel(RegExp(r'Avinash Chavan')).first);
    await tester.pumpAndSettle();
    expect(calls.last, (financialYearId: null, accountManagerId: 27));
    expect(find.byTooltip('Show everyone'), findsOneWidget);
  });

  test('people with nothing in the period get no rank, medal or rank change', () {
    // Bala collected nothing in Nov, so he has no previous rank in Dec.
    final dec = {for (final r in rankEntries(leaderboardFrom(sample(), LbPeriod.month))) r.entry.member.name: r};
    expect(dec['Bala Murugan']!.rankChange, isNull);
    expect(dec['Avinash Chavan']!.rankChange, 1); // Nov #2 → Dec #1

    final jan = CollectionsMonthwise.fromJson({...sample().toJson(), 'currentMonth': '2027-01-01'});
    final ranked = rankEntries(leaderboardFrom(jan, LbPeriod.month));
    expect(ranked.every((r) => r.isUnranked), isTrue);
    expect(ranked.every((r) => r.rankChange == null), isTrue);
  });

  test('short names skip initials', () {
    expect(shortName('Venkataravi C R'), 'Venkataravi');
    expect(shortName('C R Venkataravi'), 'Venkataravi');
    expect(shortName('S. Bala'), 'Bala');
    expect(shortName('Al'), 'Al');
  });

  testWidgets('nobody collected this month: no podium, people listed without ranks', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final jan = CollectionsMonthwise.fromJson({...sample().toJson(), 'currentMonth': '2027-01-01'});

    await tester.pumpWidget(ProviderScope(
      overrides: [collectionsMonthwiseProvider.overrideWith((ref, q) async => jan)],
      child: const MaterialApp(home: CollectionsView(args: CollectionsArgs(tab: CollectionsTab.leaderboard))),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Nothing collected yet in Jan 2027'), findsOneWidget);
    expect(find.byIcon(Icons.workspace_premium_rounded), findsNothing); // no gold crown
    expect(find.text('People'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('my-rank-pill')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing collected yet in this period'), findsOneWidget); // my details
    expect(find.text('#1'), findsNothing);
  });

  testWidgets('back from a person opened on the leaderboard returns to the leaderboard', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [collectionsMonthwiseProvider.overrideWith((ref, q) async => sample())],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const CollectionsView(args: CollectionsArgs(tab: CollectionsTab.leaderboard)),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(RegExp(r'Avinash Chavan')).first);
    await tester.pumpAndSettle();
    expect(find.text('Avinash Chavan'), findsWidgets); // person chip + overview card
    expect(find.textContaining('receipt'), findsNothing);
    expect(find.textContaining('Your rank'), findsNothing);

    // Leaving the person without the ✕ while on the Leaderboard tab must
    // not get stuck: switch tab, back pops the screen.
    await tester.tap(find.text('Leaderboard'));
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);

    // Open again, pick a person, back → leaderboard (not the screen closing).
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp(r'Avinash Chavan')).first);
    await tester.pumpAndSettle();
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsNothing);
    expect(find.textContaining('Your rank'), findsOneWidget);
    expect(find.byTooltip('Show everyone'), findsNothing);
  });

  test('search matches name or role, every word, any case', () {
    const m = LbMember(id: '6', name: 'Venkataravi C R', role: 'Sales Manager');
    expect(lbMatches(m, 'ravi'), isTrue);
    expect(lbMatches(m, 'VENKAT'), isTrue);
    expect(lbMatches(m, 'ravi manager'), isTrue);
    expect(lbMatches(m, '  sales  '), isTrue);
    expect(lbMatches(m, 'ravi executive'), isFalse);
  });

  testWidgets('leaderboard search: results keep their real rank; no match; clear', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [collectionsMonthwiseProvider.overrideWith((ref, q) async => sample())],
      child: const MaterialApp(home: CollectionsView(args: CollectionsArgs(tab: CollectionsTab.leaderboard))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Search by name or role'), findsOneWidget);

    // Dec: Avinash 1, Bala 1 (tie), me 3. Searching "venkat" shows me at #3.
    await tester.enterText(find.byType(TextField), 'venkat');
    await tester.pumpAndSettle();
    expect(find.text('Results'), findsOneWidget);
    expect(find.text('1 person'), findsOneWidget);
    expect(find.text('Venkataravi C R (you)'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Avinash Chavan'), findsNothing);
    expect(find.byIcon(Icons.workspace_premium_rounded), findsNothing); // no podium
    expect(find.textContaining('Your rank'), findsNothing);

    // Search survives a period change.
    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();
    expect(find.text('Venkataravi C R (you)'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No one matches "zzz"'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Results'), findsNothing);
    expect(find.byIcon(Icons.workspace_premium_rounded), findsOneWidget);
    expect(find.textContaining('Your rank'), findsOneWidget);

    // Tapping a result opens the person.
    await tester.enterText(find.byType(TextField), 'bala');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bala Murugan'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show everyone'), findsOneWidget);
  });
}
