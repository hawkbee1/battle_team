import 'package:battle_team/battle/world/near_drawing.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('drawingOf', () {
    UnitDrawing soldierAt(
      UnitLevel level, {
      bool wasAnimated = false,
      bool insideEye = false,
      bool canAnimate = true,
    }) => drawingOf(
      onFoot: true,
      level: level,
      insideEye: insideEye,
      wasAnimated: wasAnimated,
      canAnimate: canAnimate,
    );

    test('M7.26 a unit on foot coming near is drawn animated, and no longer '
        'as an instance', () {
      expect(
        soldierAt(UnitLevel.near),
        equals((animated: true, leaveNear: false, instanceLevel: null)),
      );
    });

    test('M7.26 a near unit on foot staying near stays animated', () {
      expect(
        soldierAt(UnitLevel.near, wasAnimated: true),
        equals((animated: true, leaveNear: false, instanceLevel: null)),
      );
    });

    test('M7.26 a unit on foot going far leaves the near drawing for a far '
        'instance', () {
      expect(
        soldierAt(UnitLevel.far, wasAnimated: true),
        equals((
          animated: false,
          leaveNear: true,
          instanceLevel: UnitLevel.far,
        )),
      );
    });

    test('M7.26 the unit the eye goes inside leaves the near drawing and is '
        'drawn nowhere', () {
      expect(
        soldierAt(UnitLevel.near, wasAnimated: true, insideEye: true),
        equals((animated: false, leaveNear: true, instanceLevel: null)),
      );
    });

    test('M7.26 a far unit on foot is a far instance', () {
      expect(
        soldierAt(UnitLevel.far),
        equals((
          animated: false,
          leaveNear: false,
          instanceLevel: UnitLevel.far,
        )),
      );
    });

    test('M7.26 a near vehicle is a near instance', () {
      expect(
        drawingOf(
          onFoot: false,
          level: UnitLevel.near,
          insideEye: false,
          wasAnimated: false,
          canAnimate: true,
        ),
        equals((
          animated: false,
          leaveNear: false,
          instanceLevel: UnitLevel.near,
        )),
      );
    });

    test('M7.26 without a near drawing a near unit on foot stays an '
        'instance', () {
      expect(
        soldierAt(UnitLevel.near, canAnimate: false),
        equals((
          animated: false,
          leaveNear: false,
          instanceLevel: UnitLevel.near,
        )),
      );
    });
  });
}
