import 'package:flutter_test/flutter_test.dart';

/// Lets the dialog a tap opened come in. Not `pumpAndSettle`: the battle's
/// cubits tick every second, and a dialog that follows them never settles.
Future<void> openDialog(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}
