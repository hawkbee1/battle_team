import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/stop_reason.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(StopReason, () {
    group('ofMessage', () {
      final cases = <HostMessage, StopReason>{
        const Goodbye(GoodbyeReason.battleEnded): StopReason.battleEnded,
        const Goodbye(GoodbyeReason.keyRevoked): StopReason.credentialRefused,
        const Goodbye(GoodbyeReason.unsupportedVersion): StopReason.outdatedApp,
        const Goodbye(GoodbyeReason.idle): StopReason.other,
        const SignInRefused(SignInRefusal.invalidCredential):
            StopReason.credentialRefused,
        const SignInRefused(SignInRefusal.noSection): StopReason.noSection,
        const SignInRefused(SignInRefusal.battleNotFound): StopReason.other,
      };
      for (final MapEntry(key: message, value: reason) in cases.entries) {
        test('reads $message as ${reason.name}', () {
          expect(StopReason.ofMessage(message), equals(reason));
        });
      }
    });

    group('ofLookup', () {
      const cases = {
        'not_signed_in': StopReason.credentialRefused,
        'not_your_battle': StopReason.noSection,
        'not_running': StopReason.notRunning,
        'no_host': StopReason.other,
      };
      for (final MapEntry(key: code, value: reason) in cases.entries) {
        test('reads $code as ${reason.name}', () {
          expect(
            StopReason.ofLookup(HostLookupException(code, status: 403)),
            equals(reason),
          );
        });
      }
    });
  });
}
