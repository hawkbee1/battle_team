import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The loading screen's picture: the designer's splash picture
/// (`assets_src/images/loading_screen.png`), cut above the loading bar
/// drawn in it, since the screen draws its own.
const loadingPicture = AssetImage('assets/images/loading_screen.jpg');

/// The size of [loadingPicture], in pixels.
const loadingPictureSize = Size(1672, 792);

/// The width of the picture its title needs, around its middle, with a
/// margin: the title spans about 535 to 1145 px.
const _titleSpan = 680.0;

/// The picture's sky at its top edge, around its middle.
const _sky = Color(0xFF3A8BEA);

/// The picture's ground at its bottom edge, around its middle.
const _ground = Color(0xFFA58D59);

/// The ground darker, at the bottom of a tall screen, under the bar.
const _groundUnder = Color(0xFF2E2A1F);

/// Where [loadingPicture] goes on a screen of [screen]: as large as covers
/// the screen, unless the title would be cut, and then as large as keeps the
/// title whole, the full width of the screen. In the middle across, a third
/// of the way down (`Alignment(0, -0.4)`): a cut takes more of the bottom,
/// where the bar is, than of the top, where the title is.
Rect loadingPictureRect(Size screen) {
  final cover = math.max(
    screen.width / loadingPictureSize.width,
    screen.height / loadingPictureSize.height,
  );
  final scale = math.min(cover, screen.width / _titleSpan);
  final size = loadingPictureSize * scale;
  return Offset(
        (screen.width - size.width) / 2,
        (screen.height - size.height) * 0.3,
      ) &
      size;
}

/// Holds the app's first frame on [binding] until [picture] is ready, so
/// that the loading screen never shows without it: the native splash, and on
/// the web the page's copy of the screen, give way to the screen whole. A
/// picture that fails to load lets the frame go too.
void holdFirstFrameForLoadingPicture(
  WidgetsBinding binding, {
  ImageProvider picture = loadingPicture,
}) {
  binding.deferFirstFrame();
  final stream = picture.resolve(ImageConfiguration.empty);
  var held = true;
  late final ImageStreamListener listener;
  void release() {
    if (!held) return;
    held = false;
    stream.removeListener(listener);
    binding.allowFirstFrame();
  }

  listener = ImageStreamListener(
    (_, _) => release(),
    onError: (_, _) => release(),
  );
  stream.addListener(listener);
}

/// {@template loading_picture}
/// The loading screen's picture (`loadingPicture`), placed by
/// `loadingPictureRect`: it covers a wide screen; on a tall one it keeps its
/// title whole, with its sky above it and its ground below it, into which its
/// edges fade (the top one barely: the title is near it). A shade at the
/// bottom keeps the bar's white text readable. Read out as the [title], a
/// heading.
///
/// The web page shows the same while the engine starts
/// (`web/loading_screen.js`), which the app's first frame replaces: change
/// both together.
/// {@endtemplate}
class LoadingPicture extends StatelessWidget {
  /// {@macro loading_picture}
  const new({required this.title, super.key});

  /// The game's name, which the picture shows.
  final String title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final screen = constraints.biggest;
      final place = loadingPictureRect(screen);
      final tall = place.height < screen.height;
      final picture = Semantics(
        header: true,
        image: true,
        label: title,
        child: const Image(
          image: loadingPicture,
          fit: BoxFit.fill,
          excludeFromSemantics: true,
        ),
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          // Above the picture its sky, below its ground, darker down to the
          // bar.
          if (tall)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: const [_sky, _sky, _ground, _groundUnder],
                  stops: [
                    0,
                    place.top / screen.height,
                    place.bottom / screen.height,
                    1,
                  ],
                ),
              ),
            ),
          Positioned.fromRect(
            rect: place,
            child: tall
                ? ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x00000000),
                        Color(0xFF000000),
                        Color(0xFF000000),
                        Color(0x00000000),
                      ],
                      stops: [0, 0.02, 0.9, 1],
                    ).createShader(bounds),
                    child: picture,
                  )
                : picture,
          ),
          // The shade under the bar's text.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x000B1A33),
                  Color(0x000B1A33),
                  Color(0xB30B1A33),
                ],
                stops: [0, 0.6, 1],
              ),
            ),
          ),
        ],
      );
    },
  );
}
