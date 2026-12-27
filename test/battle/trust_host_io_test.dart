import 'dart:io';

import 'package:battle_team/battle/trust_host_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockCertificate extends Mock implements X509Certificate;

void main() {
  group('trustHost', () {
    tearDown(() => HttpOverrides.global = null);

    test('makes every HTTP client trust the host', () {
      trustHost('appwrite.local');

      expect(
        HttpOverrides.current,
        isA<TrustHost>().having((t) => t.host, 'host', 'appwrite.local'),
      );
    });
  });

  group(TrustHost, () {
    final trust = TrustHost('appwrite.local');

    test("accepts the host's bad certificate", () {
      expect(trust.accepts('appwrite.local'), isTrue);
    });

    test("refuses another host's bad certificate", () {
      expect(trust.accepts('evil.example'), isFalse);
      expect(trust.accepts('appwrite.local.evil.example'), isFalse);
    });

    test("the clients' check accepts the host's bad certificate only", () {
      final certificate = _MockCertificate();

      expect(
        trust.acceptsCertificate(certificate, 'appwrite.local', 443),
        isTrue,
      );
      expect(
        trust.acceptsCertificate(certificate, 'evil.example', 443),
        isFalse,
      );
    });

    test('makes clients with the check set', () {
      final client = trust.createHttpClient(null);
      addTearDown(client.close);

      expect(client, isA<HttpClient>());
    });
  });
}
