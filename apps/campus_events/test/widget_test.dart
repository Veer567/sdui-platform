import 'package:campus_events/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_flutter/pulse_flutter.dart';

void main() {
  tearDown(Pulse.reset);

  testWidgets('renders home fixture banner and todays_events list', (
    tester,
  ) async {
    String? navigatedTo;

    await tester.pumpWidget(
      CampusEventsApp(
        onNavigate: (screenId, _) {
          navigatedTo = screenId;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Campus Events'), findsOneWidget);
    expect(find.text('Tech Fest 2027'), findsOneWidget);
    expect(find.text('Opening Keynote: Server-Driven UI'), findsOneWidget);
    expect(find.text('Flutter & Design Tokens Workshop'), findsOneWidget);

    await tester.tap(find.text('Tech Fest 2027'));
    await tester.pump();
    expect(navigatedTo, equals('tech-fest'));
  });
}
