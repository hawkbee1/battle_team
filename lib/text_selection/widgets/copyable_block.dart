import 'package:battle_team/text_selection/widgets/joined_selection_delegate.dart';
import 'package:flutter/widgets.dart';

/// {@template copyable_block}
/// Texts whose selected part copies as it reads (`JoinedSelectionDelegate`): a
/// `CopyableArea` is one, and what a scroll view inside it holds needs its
/// own, around each row of a list.
/// {@endtemplate}
class CopyableBlock extends StatefulWidget {
  /// {@macro copyable_block}
  const new({required this.child, this.endsLine = true, super.key});

  /// The texts.
  final Widget child;

  /// Whether what comes after the block starts a new line, as the next row of
  /// a list does.
  final bool endsLine;

  @override
  State<CopyableBlock> createState() => _CopyableBlockState();
}

class _CopyableBlockState extends State<CopyableBlock> {
  late final _delegate = JoinedSelectionDelegate(endsLine: widget.endsLine);

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _delegate, child: widget.child);
}
