import 'package:battle_rules/battle_rules.dart' show checkedName, maxNameLength;
import 'package:formz/formz.dart';

export 'package:battle_rules/battle_rules.dart' show maxNameLength;

/// Why a name typed cannot be given (Q-UNIT-34).
enum NameInputError {
  /// Nothing but spaces: the random name comes back another way.
  empty,

  /// More than [maxNameLength] characters once trimmed.
  tooLong,

  /// A control character, or one that reorders or hides text.
  hidden,
}

/// {@template name_input}
/// A unit's or a section's name as the player types it, checked by the
/// rules core's `checkedName`; its [value] once valid is the name given,
/// trimmed.
/// {@endtemplate}
final class NameInput extends FormzInput<String, NameInputError> {
  /// The name before the player changed it.
  const new pure([super.value = '']) : super.pure();

  /// {@macro name_input}
  const new dirty([super.value = '']) : super.dirty();

  /// The name to give: [value] trimmed.
  String get name => value.trim();

  @override
  NameInputError? validator(String value) {
    if (value.trim().length > maxNameLength) return NameInputError.tooLong;
    try {
      return checkedName(value) == null ? NameInputError.empty : null;
    } on FormatException {
      return NameInputError.hidden;
    }
  }
}
