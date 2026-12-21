import 'package:battle_team/battle/view/immersive_mode.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const homeIndicatorChannel = MethodChannel('battle_team/home_indicator');

  group('immersive mode', () {
    final systemUi = <Object?>[];
    final homeIndicator = <MethodCall>[];

    setUp(() {
      systemUi.clear();
      homeIndicator.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
            systemUi.add(call.arguments);
          }
          return null;
        })
        ..setMockMethodCallHandler(homeIndicatorChannel, (call) async {
          homeIndicator.add(call);
          return null;
        });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(SystemChannels.platform, null)
        ..setMockMethodCallHandler(homeIndicatorChannel, null);
    });

    test('hides the system bars on entering and gives them back on '
        'leaving', () async {
      await enterImmersiveMode();
      await leaveImmersiveMode();

      expect(
        systemUi,
        equals(['SystemUiMode.immersiveSticky', 'SystemUiMode.edgeToEdge']),
      );
      expect(homeIndicator, isEmpty);
    });

    test('hides the iPhone home indicator, and shows it on leaving', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await enterImmersiveMode();
      await leaveImmersiveMode();

      expect(
        homeIndicator.map((call) => (call.method, call.arguments)),
        equals([('hide', true), ('hide', false)]),
      );
    });

    test('goes on on an iPhone build without the native side', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(homeIndicatorChannel, null);

      await expectLater(enterImmersiveMode(), completes);
    });
  });
}
