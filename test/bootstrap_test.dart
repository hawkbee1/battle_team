import 'package:battle_team/bootstrap.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('bootstrap', () {
    test('refuses to start without the Appwrite settings', () {
      // The tests run without --dart-define-from-file.
      expect(bootstrap((_) => const SizedBox()), throwsStateError);
    });
  });
}
