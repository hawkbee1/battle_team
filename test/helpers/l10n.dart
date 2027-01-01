import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

extension AppLocalizationsTester on WidgetTester {
  /// The app's texts in the locale of the pumped `MaterialApp` (English when
  /// it names none), so that a test asserts the texts without copying them.
  AppLocalizations get l10n {
    final app = widget<MaterialApp>(find.byType(MaterialApp));
    return lookupAppLocalizations(app.locale ?? const Locale('en'));
  }

  /// The texts of the Material widgets, such as the menu of a selected text.
  MaterialLocalizations get materialL10n =>
      MaterialLocalizations.of(element(find.byType(Scaffold).first));
}
