import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/auth/model/CollectionsMonthwiseModel.dart';
import 'package:sssbuddy/core/network/DioClient.dart';
import 'package:sssbuddy/view/collections/collections_view.dart';
import 'package:sssbuddy/view/collections/widget/collections_widgets.dart' show ColSegmented;
import 'package:sssbuddy/viewModel/collections_viewmodel.dart';
import 'package:sssbuddy/viewModel/financialyear_dd_viewmodel.dart';
import 'package:sssbuddy/auth/model/FinancialYearModel.dart';

class _Years extends FinancialyearDdViewmodel {
  @override
  Future<List<Financialyearmodel>> build() async => [
        Financialyearmodel(id: 10, label: '2026-2027', startDate: '2026-04-01', endDate: '2027-03-31', isActive: true),
      ];
}

Map<String, dynamic> _json({int? managerId}) => {
      'financialYear': {'id': 10, 'label': '2026-2027', 'startDate': '2026-04-01', 'endDate': '2027-03-31'},
      'scope': 'team',
      'accountManagerId': managerId,
      'currentMonth': '2026-12-01',
      'months': [
        {'month': '2026-04-01', 'monthLabel': 'Apr 2026', 'amount': 812500, 'receiptCount': 31},
        for (final m in ['05', '06', '07', '08', '09', '10', '11'])
          {'month': '2026-$m-01', 'amount': 100000, 'receiptCount': 4},
        {'month': '2026-12-01', 'monthLabel': 'Dec 2026', 'amount': 5900, 'receiptCount': 1},
        for (final m in ['2027-01', '2027-02', '2027-03']) {'month': '$m-01', 'amount': 0, 'receiptCount': 0},
      ],
      'total': {'amount': 5634529, 'receiptCount': 261},
      'byAccountManager': managerId != null
          ? [
              {'id': 27, 'name': 'Avinash Chavan', 'roleName': 'Sales Executive', 'isMe': false, 'total': 1141661, 'receiptCount': 52, 'months': []},
            ]
          : [
              {'id': 6, 'name': 'Venkataravi C R', 'roleName': 'Sales Manager', 'isMe': true, 'total': 3871486, 'receiptCount': 180, 'months': []},
              {'id': 27, 'name': 'Avinash Chavan', 'roleName': 'Sales Executive', 'isMe': false, 'total': 1141661, 'receiptCount': 52, 'months': []},
              {'id': null, 'name': null, 'total': 5000, 'receiptCount': 2, 'months': []},
            ],
    };

void main() {
  test('parses the month-wise response', () {
    final d = CollectionsMonthwise.fromJson(_json());
    expect(d.financialYear.label, '2026-2027');
    expect(d.months.length, 12);
    expect(d.months[1].monthLabel, 'May 2026'); // built when missing
    expect(d.currentIndex, 8);
    expect(d.isFuture(9), isTrue);
    expect(d.isFuture(8), isFalse);
    expect(d.totalAmount, 5634529);
    expect(d.totalReceipts, 261);
    expect(d.byAccountManager.last.isUnassigned, isTrue);
    expect(d.byAccountManager.last.displayName, 'No account manager');
  });

  testWidgets('overview: year, month chart, top collectors; a person narrows it; Leaderboard tab', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final calls = <CollectionsQuery>[];

    await tester.pumpWidget(ProviderScope(
      overrides: [
        financialyearProvider.overrideWith(_Years.new),
        collectionsMonthwiseProvider.overrideWith((ref, q) async {
          calls.add(q);
          return CollectionsMonthwise.fromJson(_json(managerId: q.accountManagerId));
        }),
      ],
      child: const MaterialApp(home: CollectionsView()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Collected in 2026-2027'), findsOneWidget);
    // No scope label ("Whole company" / "You and your team").
    expect(find.textContaining('Whole company'), findsNothing);
    expect(find.textContaining('You and your team'), findsNothing);
    expect(find.text('₹56,34,529'), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('Best month'), findsOneWidget);
    // The chart opens on the current month.
    expect(find.text('Dec 2026'), findsWidgets);

    // Tap April's bar.
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Apr 2026')));
    await tester.pumpAndSettle();
    // No receipt counts anywhere.
    expect(find.textContaining('receipt'), findsNothing);

    await tester.scrollUntilVisible(find.textContaining('no account manager'), 200);
    expect(find.text('Top collectors this year'), findsOneWidget);
    expect(find.text('Venkataravi C R (you)'), findsOneWidget);

    await tester.tap(find.text('Avinash Chavan'));
    await tester.pumpAndSettle();
    // The current year from the year list (id 10), not the server's default.
    expect(calls.last, (financialYearId: 10, accountManagerId: 27));
    expect(find.text('Top collectors this year'), findsNothing);

    await tester.tap(find.byTooltip('Show everyone'));
    await tester.pumpAndSettle();
    expect(calls.last, (financialYearId: 10, accountManagerId: null));

    await tester.tap(find.text('Leaderboard').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('ranked by money collected'), findsOneWidget);
  });

  testWidgets('403 for a person outside the team offers to show everyone', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        financialyearProvider.overrideWith(_Years.new),
        collectionsMonthwiseProvider.overrideWith((ref, q) async {
          if (q.accountManagerId != null) {
            throw ApiException('You do not have permission to perform this action', statusCode: 403);
          }
          return CollectionsMonthwise.fromJson(_json());
        }),
      ],
      child: const MaterialApp(home: CollectionsView(args: CollectionsArgs(accountManagerId: 99))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Not in your team'), findsOneWidget);
    await tester.tap(find.text('Show everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Collected in 2026-2027'), findsOneWidget);
  });

  testWidgets('past year: no "This month", top collectors named by year, zero people left out; link opens Year', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final past = {
      ..._json(),
      'financialYear': {'id': 9, 'label': '2025-2026'},
      'currentMonth': null,
    };
    (past['byAccountManager'] as List).add(
      {'id': 40, 'name': 'Zero Person', 'roleName': 'Sales Executive', 'isMe': false, 'total': 0, 'receiptCount': 0, 'months': []},
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        financialyearProvider.overrideWith(_Years.new),
        collectionsMonthwiseProvider.overrideWith((ref, q) async => CollectionsMonthwise.fromJson(past)),
      ],
      child: const MaterialApp(home: CollectionsView()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('This month'), findsNothing);
    expect(find.text('Best month'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Top collectors in 2025-2026'), 200,
        scrollable: find.byType(Scrollable).last);
    expect(find.text('Zero Person'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'Leaderboard'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ranked by money collected'), findsOneWidget);
    // Year chip is selected: the whole year is the range.
    expect(find.text('Apr 2026 – Mar 2027 · ranked by money collected'), findsOneWidget);
  });

  testWidgets('segmented tabs: no overflow on small phones or big text; icons only when they fit', (tester) async {
    Future<int> icons(double width, double scale, List<String> labels, List<IconData> ic) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: ColSegmented(labels: labels, icons: ic, selected: labels.length - 1, onChanged: (_) {}),
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      return find.byType(Icon).evaluate().length;
    }

    const three = ['Billing', 'Collection', 'Pending'];
    const threeIcons = [Icons.receipt_long_rounded, Icons.account_balance_wallet_rounded, Icons.hourglass_bottom_rounded];
    expect(await icons(600, 1, const ['Overview', 'Leaderboard'], const [Icons.insights_rounded, Icons.emoji_events_rounded]), 2);
    for (final w in [240.0, 288.0, 358.0]) {
      for (final sc in [1.0, 1.3, 2.0]) {
        await icons(w, sc, three, threeIcons);
      }
    }
    expect(await icons(240, 2, three, threeIcons), 0);

    // Icon and label sit in the vertical centre of the bar.
    expect(await icons(600, 1, three, threeIcons), 3);
    final bar = tester.getRect(find.byType(ColSegmented));
    expect(tester.getRect(find.text('Pending')).center.dy, moreOrLessEquals(bar.center.dy, epsilon: 0.5));
    expect(tester.getRect(find.byIcon(Icons.hourglass_bottom_rounded)).center.dy,
        moreOrLessEquals(bar.center.dy, epsilon: 0.5));
  });
}
