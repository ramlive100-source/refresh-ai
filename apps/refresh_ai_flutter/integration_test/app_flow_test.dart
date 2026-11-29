import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:refresh_ai_flutter/main.dart' as app;

/// End-to-end integration test entrypoint.
/// Run with: `flutter test integration_test/app_flow_test.dart -d <deviceId>`
/// against a configured Firebase + FastAPI backend environment.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('REFRESH AI app boots cleanly', (tester) async {
    await app.main();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('REFRESH AI'), findsWidgets);
  });
}

