import 'package:flutter_test/flutter_test.dart';
import 'package:sira_kimde/main.dart';

void main() {
  testWidgets('SiraKimdeApp smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const SiraKimdeApp());

    // Verify that app title exists.
    expect(find.text('Sıra Kimde?'), findsOneWidget);
  });
}
