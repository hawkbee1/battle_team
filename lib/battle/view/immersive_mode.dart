import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where the iPhone's home indicator is told to hide: `AppDelegate.swift`
/// answers it.
const _homeIndicator = MethodChannel('battle_team/home_indicator');

/// Hides what the system draws around the app, the status bar and the
/// navigation bar, until a swipe from the edge brings them back for a
/// moment; on an iPhone, the home indicator, the line at the bottom, fades
/// out after a few seconds without a touch. A browser or a desktop window
/// has nothing to hide.
Future<void> enterImmersiveMode() => _setImmersive(on: true);

/// Gives the system's bars back: the app looks again as it did before
/// [enterImmersiveMode].
Future<void> leaveImmersiveMode() => _setImmersive(on: false);

Future<void> _setImmersive({required bool on}) async {
  await SystemChrome.setEnabledSystemUIMode(
    on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
  );
  if (defaultTargetPlatform != TargetPlatform.iOS || kIsWeb) return;
  try {
    await _homeIndicator.invokeMethod<void>('hide', on);
  } on MissingPluginException {
    // A build without the native side keeps its indicator.
  }
}
