import 'package:material_ui/material_ui.dart';

/// {@template bar_icon_button}
/// One icon of the selected unit's bar (M7 Issue 17): [label] is its tooltip
/// and its accessibility label. Off, greyed, while [onPressed] is null.
/// [pressed] is whether a button that stays pressed (the action being aimed,
/// the unit view) is; null for one that does not. A button: reachable by
/// keyboard and by screen reader.
/// {@endtemplate}
class BarIconButton extends StatelessWidget {
  /// {@macro bar_icon_button}
  const new({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.pressed,
    super.key,
  });

  /// What the button shows.
  final IconData icon;

  /// What it does, and, when it is off, why.
  final String label;

  /// What a press does; null while the button is off.
  final VoidCallback? onPressed;

  /// Whether it is pressed; null for a button that does not stay pressed.
  final bool? pressed;

  @override
  Widget build(BuildContext context) {
    final down = pressed ?? false;
    return Semantics(
      label: label,
      button: true,
      enabled: onPressed != null,
      selected: pressed,
      excludeSemantics: true,
      onTap: onPressed,
      child: IconButton(
        tooltip: label,
        onPressed: onPressed,
        isSelected: pressed,
        icon: Icon(icon),
        selectedIcon: Icon(icon),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white30,
          backgroundColor: down ? const Color(0xFF4A4220) : Colors.white10,
          side: BorderSide(
            color: down ? const Color(0xFFF6C344) : Colors.white24,
            width: down ? 2 : 1,
          ),
        ),
      ),
    );
  }
}
