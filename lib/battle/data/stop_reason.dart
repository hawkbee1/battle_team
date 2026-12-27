import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';

/// Why the connection to the battle's host stopped for good, for the player:
/// the host's last word, or the lasting refusal to give its address.
enum StopReason {
  /// The battle has ended.
  battleEnded,

  /// The account's credential was refused or revoked.
  credentialRefused,

  /// The host does not speak this version of the app.
  outdatedApp,

  /// The account has no section in the battle.
  noSection,

  /// The battle does not run: planned, or over.
  notRunning,

  /// Any other reason.
  other;

  /// The reason of the host's message [message], which stopped the client.
  static StopReason ofMessage(HostMessage message) => switch (message) {
    Goodbye(reason: GoodbyeReason.battleEnded) => battleEnded,
    Goodbye(reason: GoodbyeReason.keyRevoked) ||
    SignInRefused(reason: SignInRefusal.invalidCredential) => credentialRefused,
    Goodbye(reason: GoodbyeReason.unsupportedVersion) => outdatedApp,
    SignInRefused(reason: SignInRefusal.noSection) => noSection,
    _ => other,
  };

  /// The reason of the refusal [refused] to give the host's address.
  static StopReason ofLookup(HostLookupException refused) =>
      switch (refused.code) {
        'not_signed_in' => credentialRefused,
        'not_your_battle' => noSection,
        'not_running' => notRunning,
        _ => other,
      };
}
