import 'package:flutter_test/flutter_test.dart';

import 'package:daily_flutter/main.dart';

void main() {
  testWidgets('App startet und zeigt Tab-Navigation', (WidgetTester tester) async {
    await tester.pumpWidget(const DailyApp());

    expect(find.text('Heute'), findsWidgets);
    expect(find.text('Kalender'), findsWidgets);
    expect(find.text('Aufgaben'), findsWidgets);
    expect(find.text('Notizen'), findsWidgets);
  });
}
