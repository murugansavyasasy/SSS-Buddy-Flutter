import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/components/whatsapp_chat.dart';
import 'package:sssbuddy/view/school_detail/schooldetail_view.dart';

void main() {
  test('WhatsApp chat links for Indian mobiles', () {
    expect(canWhatsAppChat('98765 43210'), isTrue);
    expect(canWhatsAppChat('+91 98765-43210'), isTrue);
    expect(canWhatsAppChat('09876543210'), isTrue);
    expect(canWhatsAppChat('-'), isFalse);
    expect(canWhatsAppChat('044 2345 678'), isFalse);

    expect(whatsAppChatUri('+91 98765 43210').toString(), 'whatsapp://send?phone=919876543210');
    expect(whatsAppChatUri('09876543210', web: true).toString(), 'https://wa.me/919876543210');
  });

  testWidgets('contact persons: WhatsApp left of Call; nothing for a missing number', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(
        home: SchooldetailView(item: {
          'SchoolName': 'Test School',
          'ContactPerson1': 'Priya',
          'ContactNumber1': '9876543210',
          'ContactPerson2': '',
          'ContactNumber2': '',
        }),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byTooltip('Call Priya'), 200, scrollable: find.byType(Scrollable).first);

    final wa = find.byTooltip('WhatsApp Priya');
    final call = find.byTooltip('Call Priya');
    expect(wa, findsOneWidget);
    expect(call, findsOneWidget);
    expect(tester.getCenter(wa).dx, lessThan(tester.getCenter(call).dx));
    expect(tester.getCenter(wa).dy, moreOrLessEquals(tester.getCenter(call).dy, epsilon: 0.5));
    expect(find.byType(WhatsAppGlyph), findsOneWidget); // second contact has no number
    expect(find.byTooltip('Call -'), findsNothing);
  });
}
