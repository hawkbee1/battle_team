import 'dart:math' as math;

/// [color], a linear RGB colour, in OKLab: lightness, then the green–red and
/// blue–yellow axes (Björn Ottosson's matrices for linear sRGB).
(double, double, double) oklabOf((double, double, double) color) {
  final (red, green, blue) = color;
  double cubeRoot(double value) => math.pow(value, 1 / 3).toDouble();
  final l = cubeRoot(
    0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue,
  );
  final m = cubeRoot(
    0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue,
  );
  final s = cubeRoot(
    0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue,
  );
  return (
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

/// How far apart two linear RGB colours look: their distance in OKLab × 100,
/// the measure `team_colours.dart` uses for the teams (under 10 is hard to
/// tell apart).
double terrainContrast((double, double, double) a, (double, double, double) b) {
  final (l1, a1, b1) = oklabOf(a);
  final (l2, a2, b2) = oklabOf(b);
  final dl = l1 - l2;
  final da = a1 - a2;
  final db = b1 - b2;
  return 100 * math.sqrt(dl * dl + da * da + db * db);
}

/// How colourful a linear RGB colour is: its OKLCh chroma × 100, 0 for a
/// grey.
double chromaOf((double, double, double) color) {
  final (_, a, b) = oklabOf(color);
  return 100 * math.sqrt(a * a + b * b);
}
