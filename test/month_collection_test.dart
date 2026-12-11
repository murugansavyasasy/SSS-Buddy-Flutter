import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/auth/model/MonthCollectionModel.dart';
import 'package:sssbuddy/components/month_collection_card.dart';
import 'package:sssbuddy/utils/inr_format.dart';
import 'package:sssbuddy/viewModel/collections_viewmodel.dart';

Widget _home(Future<MonthCollection> Function() load) => ProviderScope(
      overrides: [monthCollectionProvider.overrideWith((ref) => load())],
      child: const MaterialApp(home: Scaffold(body: MonthCollectionSection())),
    );

void main() {
  test('parses the current-month response', () {
    final m = MonthCollection.fromJson({
      'month': '2026-12-01',
      'monthLabel': 'Dec 2026',
      'scope': 'all',
      'billing': 8035776,
      'collection': '723899.50',
    });
    expect(m.month, DateTime(2026, 12, 1));
    expect(m.monthLabel, 'Dec 2026');
    expect(m.isCompanyWide, isTrue);
    expect(m.billing, 8035776);
    expect(m.collection, 723899.5);
    expect(m.isEmpty, isFalse);
    expect(MonthCollection.fromJson({'scope': 'team', 'billing': 0, 'collection': null}).isEmpty, isTrue);
  });

  test('short ₹ for the bars', () {
    expect(inrShort(8035776), '₹80.4L');
    expect(inrShort(723899), '₹7.2L');
    expect(inrShort(123456789), '₹12.3Cr');
    expect(inrShort(45600), '₹45.6K');
    expect(inrShort(100000), '₹1L');
    expect(inrShort(950), '₹950');
  });

  testWidgets('one card: bars to scale, collection as the big number, facts below', (tester) async {
    await tester.pumpWidget(_home(() async => const MonthCollection(
          monthLabel: 'Dec 2026', scope: 'team', billing: 8035776, collection: 723899)));
    await tester.pumpAndSettle();
    expect(find.text('This month · Dec 2026'), findsOneWidget);
    expect(find.text('₹80.4L'), findsOneWidget);
    expect(find.text('₹7.2L'), findsOneWidget);
    expect(find.text('₹7,23,899'), findsOneWidget);
    expect(find.text('Billed: ₹80,35,776'), findsOneWidget);
    // No scope label at all.
    expect(find.text('Your schools and your team'), findsNothing);
    expect(find.text('Whole company'), findsNothing);

    await tester.tap(find.byTooltip('What do these mean?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('invoices raised this month'), findsOneWidget);
  });

  testWidgets('company-wide scope: no "Whole company" label', (tester) async {
    await tester.pumpWidget(_home(() async => const MonthCollection(scope: 'all', billing: 5000)));
    await tester.pumpAndSettle();
    expect(find.text('Whole company'), findsNothing);
    expect(find.text('No payments received yet'), findsOneWidget);
  });

  testWidgets('hidden when both totals are zero', (tester) async {
    await tester.pumpWidget(_home(() async => const MonthCollection(monthLabel: 'Dec 2026', scope: 'team')));
    await tester.pumpAndSettle();
    expect(find.text('This month'), findsNothing);
  });

  testWidgets('hidden when the call fails', (tester) async {
    await tester.pumpWidget(_home(() async => throw Exception('offline')));
    await tester.pumpAndSettle();
    expect(find.text('This month'), findsNothing);
  });
}
