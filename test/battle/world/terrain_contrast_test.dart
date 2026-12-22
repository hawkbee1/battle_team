import 'dart:math' as math;

import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/battle/world/team_colours.dart';
import 'package:battle_team/battle/world/terrain_contrast.dart';
import 'package:battle_team/battle/world/weather_look.dart';
import 'package:battle_team/fog/model/fog_shading.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Colour = (double, double, double);

/// The ground's colours before M7 Issue 34, the floor the new ones are
/// measured against.
const _before = <String, _Colour>{
  'grass': (0.47, 0.62, 0.31),
  'forest_floor': (0.27, 0.42, 0.22),
  'sand': (0.86, 0.80, 0.58),
  'mud': (0.45, 0.38, 0.28),
  'rock': (0.55, 0.54, 0.52),
  'road': (0.36, 0.36, 0.38),
  'town_street': (0.56, 0.54, 0.50),
  'mountain': (0.48, 0.45, 0.42),
  'river': (0.27, 0.47, 0.75),
  'lake': (0.22, 0.42, 0.70),
};

/// The terrains that meet on the maps.
const _neighbours = [
  ('grass', 'forest_floor'),
  ('grass', 'road'),
  ('road', 'town_street'),
  ('grass', 'river'),
  ('river', 'lake'),
  ('rock', 'mountain'),
  ('sand', 'grass'),
  ('mud', 'grass'),
];

/// The slope's grey on flat ground (`terrainArrays`): 0.55 + 0.45 × the
/// light's height, (-1, 2, -1) normalised.
final double _flatShade = 0.55 + 0.45 * 2 / math.sqrt(6);

_Colour _mix(_Colour from, _Colour to, double amount) => (
  from.$1 + (to.$1 - from.$1) * amount,
  from.$2 + (to.$2 - from.$2) * amount,
  from.$3 + (to.$3 - from.$3) * amount,
);

_Colour _flat(_Colour colour) =>
    (colour.$1 * _flatShade, colour.$2 * _flatShade, colour.$3 * _flatShade);

/// How the ground's shader shows a colour: flat, then under the fog seen
/// once, and under each weather's haze at mid-distance, where it has taken
/// half of the ground's colour (`ground.fmat`).
final _looks = <String, _Colour Function(_Colour)>{
  'open': _flat,
  'seen once': (colour) =>
      _mix(FogShade.tint, _flat(colour), FogShade.seenKeeps),
  for (final MapEntry(key: weather, value: look) in weatherLooks.entries)
    '$weather haze': (colour) => _mix(_flat(colour), look.haze, 0.5),
};

_Colour _team(int argb) {
  final linear = srgbToLinear(argb);
  return (linear.x, linear.y, linear.z);
}

void main() {
  group('oklabOf', () {
    test('puts white at lightness 1 and black at 0, with no hue', () {
      final (whiteL, whiteA, whiteB) = oklabOf((1, 1, 1));
      expect(whiteL, closeTo(1, 1e-4));
      expect(whiteA, closeTo(0, 1e-4));
      expect(whiteB, closeTo(0, 1e-4));
      expect(oklabOf((0, 0, 0)), (0, 0, 0));
    });

    test('puts red towards +a and blue towards -b', () {
      final (_, redA, _) = oklabOf((1, 0, 0));
      final (_, _, blueB) = oklabOf((0, 0, 1));
      expect(redA, closeTo(0.2249, 1e-4));
      expect(blueB, closeTo(-0.3115, 1e-4));
    });
  });

  group('terrainContrast', () {
    test('is 0 between a colour and itself', () {
      expect(terrainContrast((0.3, 0.5, 0.1), (0.3, 0.5, 0.1)), 0);
    });

    test('is 100 between black and white', () {
      expect(terrainContrast((0, 0, 0), (1, 1, 1)), closeTo(100, 0.01));
    });

    test('is the same either way round', () {
      const a = (0.1, 0.4, 0.03);
      const b = (0.05, 0.05, 0.06);
      expect(terrainContrast(a, b), terrainContrast(b, a));
    });
  });

  group('chromaOf', () {
    test('is 0 for a grey', () {
      expect(chromaOf((0.4, 0.4, 0.4)), closeTo(0, 1e-3));
    });

    test('is the OKLCh chroma of pure red', () {
      expect(chromaOf((1, 0, 0)), closeTo(25.77, 0.01));
    });
  });

  group('terrainColors', () {
    test('covers the terrains it had', () {
      expect(terrainColors.keys, unorderedEquals(_before.keys));
    });

    test('gives every terrain more chroma than before', () {
      for (final MapEntry(key: name, value: colour) in terrainColors.entries) {
        expect(
          chromaOf(colour),
          greaterThan(chromaOf(_before[name]!)),
          reason: name,
        );
      }
    });

    test('keeps every terrain 15 or more from each team colour', () {
      for (final MapEntry(key: name, value: colour) in terrainColors.entries) {
        for (final argb in teamPalette) {
          expect(
            terrainContrast(colour, _team(argb)),
            greaterThanOrEqualTo(15),
            reason: '$name and ${argb.toRadixString(16)}',
          );
        }
      }
    });

    test('sets the terrains that meet further apart than before, in the '
        'open', () {
      for (final (a, b) in _neighbours) {
        expect(
          terrainContrast(terrainColors[a]!, terrainColors[b]!),
          greaterThan(terrainContrast(_before[a]!, _before[b]!)),
          reason: '$a and $b',
        );
      }
    });

    test('keeps the terrains that meet at least as far apart as before, '
        'under the fog and the haze', () {
      for (final MapEntry(key: look, value: shown) in _looks.entries) {
        for (final (a, b) in _neighbours) {
          final floor = terrainContrast(shown(_before[a]!), shown(_before[b]!));
          expect(
            terrainContrast(shown(terrainColors[a]!), shown(terrainColors[b]!)),
            greaterThanOrEqualTo(floor),
            reason: '$a and $b, $look',
          );
        }
      }
    });
  });
}
