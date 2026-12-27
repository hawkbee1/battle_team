import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/widgets/unit_meter.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:material_ui/material_ui.dart';

/// {@template unit_vitals}
/// The hit points and the AP of [unit] as bars: the AP are [ap] now, a dash
/// while unknown, out of the most its state says.
/// {@endtemplate}
class UnitVitals extends StatelessWidget {
  /// {@macro unit_vitals}
  const new({required this.unit, required this.ap, super.key});

  /// The unit.
  final UnitView unit;

  /// Its AP now; null when unknown.
  final double? ap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ap = this.ap;
    final max = unit.private?.ap.max;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UnitMeter(
          label: l10n.unitCardHp(
            unit.hp.toStringAsFixed(0),
            unit.maxHp.toStringAsFixed(0),
          ),
          value: unit.maxHp > 0 ? unit.hp / unit.maxHp : 0,
          color: const Color(0xFF9CBC7E),
        ),
        UnitMeter(
          label: l10n.unitCardAp(
            ap == null ? '–' : formatAp(double.parse(ap.toStringAsFixed(1))),
            formatAp(max ?? 0),
          ),
          value: ap == null || max == null || max <= 0 ? 0 : ap / max,
          color: const Color(0xFF82AEE8),
        ),
      ],
    );
  }
}
