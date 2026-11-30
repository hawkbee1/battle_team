// coverage:ignore-file
// Platform glue: the browser's own context menu exists on the web only, and
// the tests do not run in a browser.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps the browser's context menu from opening over the map, so that a
/// right-click on the web opens the place menu (M7 Issue 17). It has no effect
/// on the other platforms.
void disableBrowserContextMenu() {
  if (kIsWeb) unawaited(BrowserContextMenu.disableContextMenu());
}

/// Gives the browser's context menu back, when the battle screen goes.
void enableBrowserContextMenu() {
  if (kIsWeb) unawaited(BrowserContextMenu.enableContextMenu());
}
