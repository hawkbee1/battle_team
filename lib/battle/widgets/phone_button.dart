import 'package:material_ui/material_ui.dart';

/// {@template phone_button}
/// A square button with rounded corners (radius 8), an elevation and its
/// shade, which a phone's screen carries in a corner: the action button holds
/// the picture `assets/icons/action.png` (see [PhoneButton.picture]), the
/// settings button an icon. The [label] is its tooltip and its accessibility
/// label; while [pressed] it has a gold border. Its [size] is that of a
/// comfortable touch target. It takes no margin: the one who places it does.
/// {@endtemplate}
class PhoneButton extends StatelessWidget {
  /// {@macro phone_button}
  const new({
    required this.label,
    required this.onPressed,
    required this.child,
    this.pressed = false,
    super.key,
  });

  /// A button with the picture at [asset], white on a transparent ground.
  factory picture({
    required String label,
    required VoidCallback onPressed,
    required String asset,
    bool pressed = false,
    Key? key,
  }) => .new(
    key: key,
    label: label,
    onPressed: onPressed,
    pressed: pressed,
    child: Image.asset(
      asset,
      width: 36,
      height: 36,
      excludeFromSemantics: true,
    ),
  );

  /// A button with [icon].
  factory icon({
    required String label,
    required VoidCallback onPressed,
    required IconData icon,
    bool pressed = false,
    Key? key,
  }) => .new(
    key: key,
    label: label,
    onPressed: onPressed,
    pressed: pressed,
    child: Icon(icon, color: Colors.white, size: 28),
  );

  /// The side of the button, in logical pixels.
  static const size = 56.0;

  /// What the button says, as its tooltip and its accessibility label.
  final String label;

  /// Pressed.
  final VoidCallback onPressed;

  /// Whether what it opens is open.
  final bool pressed;

  /// The picture or the icon it carries.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(
        color: pressed ? const Color(0xFFF6C344) : Colors.white24,
        width: pressed ? 2 : 1,
      ),
    );
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: pressed,
        excludeSemantics: true,
        onTap: onPressed,
        child: Material(
          color: const Color(0xFF1E2228),
          elevation: 6,
          shadowColor: Colors.black,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox.square(
              dimension: size,
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}
