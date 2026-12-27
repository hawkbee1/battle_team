import 'package:formz/formz.dart';

/// Why an amount typed cannot be sent.
enum ShareAmountError {
  /// Nothing typed, or no more than zero.
  notPositive,

  /// Not a whole number.
  notANumber,

  /// More than [ShareAmount.maxDigits] digits.
  tooLong,
}

/// {@template share_amount}
/// The amount of money the player types in the share menu: a whole number of
/// w€ above zero, of at most [maxDigits] digits. Whether the section has the
/// money is the pre-check's and the host's to say.
/// {@endtemplate}
final class ShareAmount extends FormzInput<String, ShareAmountError> {
  /// Nothing typed yet.
  const new pure([super.value = '']) : super.pure();

  /// {@macro share_amount}
  const new dirty([super.value = '']) : super.dirty();

  /// The most digits an amount has.
  static const maxDigits = 9;

  /// The amount, once valid.
  int get amount => int.parse(value);

  @override
  ShareAmountError? validator(String value) {
    if (value.length > maxDigits) return ShareAmountError.tooLong;
    if (!RegExp(r'^\d*$').hasMatch(value)) return ShareAmountError.notANumber;
    return (int.tryParse(value) ?? 0) > 0 ? null : ShareAmountError.notPositive;
  }
}
