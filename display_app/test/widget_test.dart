import 'package:flutter_test/flutter_test.dart';
import 'package:display_app/main.dart';

void main() {
  testWidgets('Display app smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const DisplayApp());
    // Verify that the app starts without crashing.
    expect(find.byType(DisplayApp), findsOneWidget);
  });
}
