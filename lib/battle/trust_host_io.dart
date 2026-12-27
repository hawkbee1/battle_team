import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Accepts [host]'s self-signed certificate in every `dart:io` HTTP client:
/// the host lookup and the battle socket reach the local stack through
/// Traefik's default certificate.
void trustHost(String host) {
  HttpOverrides.global = TrustHost(host);
}

/// {@template trust_host}
/// HTTP clients that accept a bad certificate from [host] only.
/// {@endtemplate}
@visibleForTesting
class TrustHost extends HttpOverrides {
  /// {@macro trust_host}
  new(this.host);

  /// The host whose bad certificate is accepted.
  final String host;

  /// Whether a bad certificate of [certificateHost] is accepted.
  bool accepts(String certificateHost) => certificateHost == host;

  /// The check a client runs on a bad [certificate] of [certificateHost] at
  /// [port]: only the host's is accepted.
  bool acceptsCertificate(
    X509Certificate certificate,
    String certificateHost,
    int port,
  ) => accepts(certificateHost);

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..badCertificateCallback = acceptsCertificate;
}
