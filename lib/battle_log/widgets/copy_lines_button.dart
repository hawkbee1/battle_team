import 'package:battle_stats/battle_stats.dart' show LogLine;
import 'package:battle_team/battle_log/model/log_line_texts.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// {@template copy_lines_button}
/// Copies [lines], all of them and not only those on the screen, one row of
/// text each, and says how many. It needs no drag nor long press: a keyboard,
/// a switch and a screen reader reach it. Off while there is no line.
/// {@endtemplate}
class CopyLinesButton extends StatelessWidget {
  /// {@macro copy_lines_button}
  const new({required this.lines, required this.texts, super.key});

  /// The lines to copy, in order.
  final List<LogLine> lines;

  /// Their words.
  final LogLineTexts texts;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.copy_all),
    tooltip: context.l10n.battleLogCopy,
    onPressed: lines.isEmpty ? null : () => _copy(context),
  );

  Future<void> _copy(BuildContext context) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    var said = l10n.battleLogCopied(lines.length);
    try {
      await Clipboard.setData(ClipboardData(text: texts.copyOf(lines)));
    } on PlatformException {
      // A browser that forbids it, or a text too long for Android.
      said = l10n.battleLogCopyFailed;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(said)));
  }
}
