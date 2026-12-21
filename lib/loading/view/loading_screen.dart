import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/loading/widgets/loading_bar.dart';
import 'package:battle_team/loading/widgets/loading_picture.dart';
import 'package:material_ui/material_ui.dart';

/// {@template loading_screen}
/// What the app shows while it loads: while it starts, while it looks for the
/// player's battle and while the battle's map, units and 3D load. The game's
/// splash picture with its title (`LoadingPicture`), then, at the bottom,
/// [label] over the bar of [progress] (`LoadingBar`) and the game's motto,
/// and the [action] in the top right corner. It fits a phone held either
/// way, a tablet and a desktop: the picture covers a wide screen and keeps
/// its title whole on a tall one. It fills its parent, which gives it a
/// `Material` (a `Scaffold`).
/// {@endtemplate}
class LoadingScreen extends StatelessWidget {
  /// {@macro loading_screen}
  const new({required this.label, this.progress, this.action, super.key});

  /// What is loading.
  final String label;

  /// How much is loaded, from 0 to 1; null when it is not known, and the bar
  /// sweeps.
  final double? progress;

  /// A way out while it loads, such as the log-out button while the battle
  /// is looked for; none when null.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Stack(
      fit: StackFit.expand,
      children: [
        LoadingPicture(title: l10n.battleTitle),
        SafeArea(
          minimum: const EdgeInsets.all(16),
          child: Column(
            children: [
              const Spacer(),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: LoadingBar(label: label, progress: progress),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.loadingTagline,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xE6FFFFFF),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  shadows: [
                    Shadow(
                      color: Color(0x99000000),
                      offset: Offset(0, 1),
                      blurRadius: 3,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (action case final action?)
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: IconButtonTheme(
                data: IconButtonThemeData(
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0x66000000),
                  ),
                ),
                child: Padding(padding: const EdgeInsets.all(8), child: action),
              ),
            ),
          ),
      ],
    );
  }
}
