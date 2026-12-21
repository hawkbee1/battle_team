import 'package:battle_team/loading/widgets/loading_palette.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// {@template loading_bar}
/// What the loading screen says is loading: [label] over a gold bar in a navy
/// frame, and the share loaded, as a percentage in the language of the app,
/// on the bar's right. Without a [progress] the bar sweeps and no percentage
/// shows. The bar keeps its place either way: the percentage's room stays on
/// both of its sides.
/// {@endtemplate}
class LoadingBar extends StatelessWidget {
  /// {@macro loading_bar}
  const new({required this.label, this.progress, super.key});

  /// What is loading.
  final String label;

  /// How much is loaded, from 0 to 1; null when it is not known.
  final double? progress;

  /// The room the percentage takes on the bar's right, and the same on its
  /// left so that the bar stays in the middle.
  static const _percentWidth = 64.0;

  @override
  Widget build(BuildContext context) {
    final value = progress?.clamp(0.0, 1.0);
    final percent = switch (value) {
      final value? => NumberFormat.percentPattern(
        Localizations.localeOf(context).toLanguageTag(),
      ).format(value),
      null => null,
    };
    final strong = loadingBlack.copyWith(
      color: Colors.white,
      shadows: const [
        Shadow(color: Color(0x99000000), offset: Offset(0, 2), blurRadius: 4),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The bar says it, with its share.
        ExcludeSemantics(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: strong.copyWith(fontSize: 20),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const SizedBox(width: _percentWidth),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: loadingNavy,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xCCFFFFFF), width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 14,
                    borderRadius: BorderRadius.circular(8),
                    color: loadingGold,
                    backgroundColor: const Color(0xFF2C3E66),
                    stopIndicatorRadius: 0,
                    trackGap: 0,
                    semanticsLabel: label,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: _percentWidth,
              child: percent == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          percent,
                          style: strong.copyWith(fontSize: 18),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}
