import 'package:material_ui/material_ui.dart';

/// {@template unit_meter}
/// A label and a bar filled to [value], from 0 to 1.
/// {@endtemplate}
class UnitMeter extends StatelessWidget {
  /// {@macro unit_meter}
  const new({
    required this.label,
    required this.value,
    required this.color,
    super.key,
  });

  /// What the bar counts.
  final String label;

  /// How full it is, from 0 to 1.
  final double value;

  /// The colour of the fill.
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        LinearProgressIndicator(
          value: value.clamp(0, 1),
          color: color,
          backgroundColor: Colors.white12,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
      ],
    ),
  );
}
