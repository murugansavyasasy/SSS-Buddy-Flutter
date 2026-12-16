import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sssbuddy/components/keyboard_inset_padding.dart';

void main() {
  Widget page(FocusNode node) => MaterialApp(
        home: MediaQuery(
          // A keyboard inset is reported, as a stale Samsung keyboard does.
          data: const MediaQueryData(
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: KeyboardInsetPadding(
              child: Column(
                children: [
                  TextField(focusNode: node),
                  const Expanded(child: SizedBox(key: Key('fill'))),
                ],
              ),
            ),
          ),
        ),
      );

  testWidgets('ignores the inset while no text field has focus',
      (tester) async {
    final node = FocusNode();
    await tester.pumpWidget(page(node));
    final fullHeight = tester.getBottomLeft(find.byKey(const Key('fill'))).dy;
    expect(fullHeight, tester.getSize(find.byType(Scaffold)).height);

    node.requestFocus();
    await tester.pump();
    expect(tester.getBottomLeft(find.byKey(const Key('fill'))).dy, fullHeight - 300);

    node.unfocus();
    await tester.pump();
    expect(tester.getBottomLeft(find.byKey(const Key('fill'))).dy, fullHeight);
    node.dispose();
  });
}
