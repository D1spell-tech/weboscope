import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weboscope/core/i18n.dart';
import 'package:weboscope/ui/common.dart';

void main() {
  setUp(() {
    gLocale = 'en';
  });

  testWidgets('notice can expand, hide, and be restored', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CollapsibleNotice(
            title: 'Safety note',
            message: 'Details of the safety note.',
          ),
        ),
      ),
    );

    expect(find.text('Details of the safety note.'), findsNothing);

    await tester.tap(find.byTooltip('Expand notice'));
    await tester.pumpAndSettle();
    expect(find.text('Details of the safety note.'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide notice'));
    await tester.pumpAndSettle();
    expect(find.text('Details of the safety note.'), findsNothing);

    await tester.tap(find.byTooltip('Show notice'));
    await tester.pumpAndSettle();
    expect(find.text('Safety note'), findsOneWidget);
  });
}
