import 'package:battle_team/loading/loading.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

/// The share of the picture's width its title needs.
const double _titleShare = 680 / 1672;

/// An image's stream that the test fills, or fails.
class _LateImage extends ImageStreamCompleter {
  void show(ImageInfo image) => setImage(image);

  void fail() => reportError(exception: StateError('no picture'));
}

/// An image provider whose image comes when the test says.
class _LatePicture extends ImageProvider<_LatePicture> {
  final image = _LateImage();

  @override
  Future<_LatePicture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_LatePicture key, ImageDecoderCallback _) =>
      image;
}

void main() {
  group('loadingPictureRect', () {
    test('covers a wide screen, taking more of the bottom than of the top', () {
      const screen = Size(915, 412);
      final place = loadingPictureRect(screen);

      expect(place.width, equals(915));
      expect(place.height, greaterThan(412));
      expect(place.contains(Offset.zero), isTrue);
      final cutTop = -place.top;
      final cutBottom = place.bottom - 412;
      expect(cutBottom, closeTo(cutTop * 7 / 3, 0.001));
    });

    test('covers a desktop, cut at its sides', () {
      const screen = Size(1280, 800);
      final place = loadingPictureRect(screen);

      expect(place.height, closeTo(800, 0.001));
      expect(place.width, greaterThan(1280));
      expect(place.center.dx, closeTo(640, 0.001));
    });

    for (final screen in const [Size(412, 915), Size(800, 1280)]) {
      test('keeps the title whole across a tall $screen, a third of the way '
          'down', () {
        final place = loadingPictureRect(screen);

        expect(place.width * _titleShare, closeTo(screen.width, 0.001));
        expect(place.center.dx, closeTo(screen.width / 2, 0.001));
        expect(place.height, lessThan(screen.height));
        expect(place.top, closeTo((screen.height - place.height) * 0.3, 0.001));
      });
    }

    test('keeps the picture as it is drawn, never stretched', () {
      for (final screen in const [Size(412, 915), Size(2560, 1080)]) {
        final place = loadingPictureRect(screen);
        expect(
          place.width / place.height,
          closeTo(loadingPictureSize.aspectRatio, 0.0001),
        );
      }
    });
  });

  group(LoadingPicture, () {
    Future<void> pumpPicture(WidgetTester tester, Size size) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpApp(
        const Scaffold(body: LoadingPicture(title: 'Battle Team')),
      );
    }

    testWidgets('on a wide screen, the picture alone, where '
        'loadingPictureRect puts it', (tester) async {
      await pumpPicture(tester, const Size(915, 412));

      expect(find.byType(ShaderMask), findsNothing);
      expect(
        tester.getRect(find.byType(Image)),
        equals(loadingPictureRect(const Size(915, 412))),
      );
    });

    testWidgets('on a tall screen, has its sky above it and its ground below '
        'it, into which it fades', (tester) async {
      const screen = Size(412, 915);
      await pumpPicture(tester, screen);

      final place = loadingPictureRect(screen);
      expect(tester.getRect(find.byType(ShaderMask)), equals(place));
      final fill = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(LoadingPicture),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((box) => (box.decoration as BoxDecoration).gradient!)
          .first;
      expect(
        fill.stops,
        equals([0, place.top / screen.height, place.bottom / screen.height, 1]),
      );
      expect(fill.colors[1], equals(const Color(0xFF3A8BEA)));
      expect(fill.colors[2], equals(const Color(0xFFA58D59)));
    });

    testWidgets('is read as one heading, the title', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPicture(tester, const Size(412, 915));

      expect(find.bySemanticsLabel('Battle Team'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Battle Team')),
        matchesSemantics(label: 'Battle Team', isHeader: true, isImage: true),
      );
      semantics.dispose();
    });
  });

  group('holdFirstFrameForLoadingPicture', () {
    testWidgets('holds the first frame until the picture comes', (
      tester,
    ) async {
      final picture = _LatePicture();
      final image = await tester.runAsync(createTestImage);

      holdFirstFrameForLoadingPicture(tester.binding, picture: picture);
      expect(tester.binding.sendFramesToEngine, isFalse);

      picture.image.show(ImageInfo(image: image!));
      expect(tester.binding.sendFramesToEngine, isTrue);
    });

    testWidgets('lets the first frame go when the picture fails', (
      tester,
    ) async {
      final picture = _LatePicture();

      holdFirstFrameForLoadingPicture(tester.binding, picture: picture);
      expect(tester.binding.sendFramesToEngine, isFalse);

      picture.image.fail();
      expect(tester.binding.sendFramesToEngine, isTrue);
    });
  });
}
