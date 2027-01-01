import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pump_app.dart';

/// Keeps what the app copies to the clipboard during the test: a function
/// that gives the last text copied, or null.
String? Function() captureClipboard(WidgetTester tester) {
  String? copied;
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call case MethodCall(
        method: 'Clipboard.setData',
        arguments: {'text': final String text},
      )) {
        copied = text;
      }
      return null;
    });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return () => copied;
}

extension SelectText on WidgetTester {
  /// Pumps [area] in a page, and then only the frames it asks for: a still
  /// screen draws no other.
  Future<void> pumpStill(Widget area) async {
    await pumpApp(Scaffold(body: area));
    while (binding.hasScheduledFrame) {
      await pump();
    }
  }

  /// Selects with the mouse the texts from the start of [from] to the end of
  /// [to].
  Future<void> dragSelect(Finder from, Finder to) async {
    final gesture = await startGesture(
      getTopLeft(from) + const Offset(1, 4),
      kind: PointerDeviceKind.mouse,
    );
    await pump();
    await gesture.moveTo(getBottomRight(to) - const Offset(1, 4));
    await pump();
    await gesture.up();
    await pumpAndSettle();
  }

  /// Presses [key] while [modifiers] are held: Ctrl alone by default.
  Future<void> sendShortcut(
    LogicalKeyboardKey key, {
    List<LogicalKeyboardKey> modifiers = const [LogicalKeyboardKey.controlLeft],
  }) async {
    for (final modifier in modifiers) {
      await sendKeyDownEvent(modifier);
    }
    await sendKeyEvent(key);
    for (final modifier in modifiers.reversed) {
      await sendKeyUpEvent(modifier);
    }
    await pumpAndSettle();
  }

  /// Checks that the player can select the whole of the one [text], and copy
  /// it.
  Future<void> expectCopyable(Finder text) async {
    final copied = captureClipboard(this);
    await dragSelect(text, text);
    await sendShortcut(LogicalKeyboardKey.keyC);
    expect(copied(), equals(widget<Text>(text).data));
  }
}
