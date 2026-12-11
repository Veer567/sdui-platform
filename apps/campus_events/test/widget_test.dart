import 'package:campus_events/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

void main() {
  testWidgets('home shows the app title and SDK version', (tester) async {
    await tester.pumpWidget(const CampusEventsApp());

    expect(find.text('Campus Events'), findsOneWidget);
    expect(find.text('Pulse SDK $pulseSdkVersion'), findsOneWidget);
  });
}
