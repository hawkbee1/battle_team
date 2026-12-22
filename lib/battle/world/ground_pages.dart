// POC (branch poc/streamed-world): the ground's terrain and fog as textures,
// read by the ground's material (`assets/materials/ground.fmat`).
//
// A page is the cells of one root tile of the ground's quadtree
// (`GroundGrid.roots`): every tile under that root draws with the page's two
// textures, one texel a cell. A texture as large as the map would pass what
// a phone or a browser takes for sure (4,096 texels a side; `saint_lo` is
// 5,000 cells long), and a fog change would upload all of it.

import 'dart:typed_data';

import 'package:battle_map/battle_map.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/battle/world/diagonal_ground.dart';
import 'package:battle_team/battle/world/ground_tiles.dart';
import 'package:battle_team/fog/model/fog_model.dart';
import 'package:battle_team/fog/model/fog_shading.dart';

/// The texels along a page of [cells], from west to east: one a cell.
int pageWidth(CellRect cells) => cells.x1 - cells.x0 + 1;

/// The texels along a page of [cells], from north to south: one a cell.
int pageHeight(CellRect cells) => cells.y1 - cells.y0 + 1;

/// The alpha byte of a terrain in the page's texture: its
/// [terrainDrawOrder], 0 to 3, spread over the byte (85 a step) so that the
/// material reads it back as `round(alpha × 3)`.
int drawOrderByte(String terrain) => terrainDrawOrder(terrain) * 85;

/// The cells round a page that its terrain's texture holds too, on each
/// side: the ground's material draws a cell on the diagonal from its
/// neighbours and theirs (`cornerTerrain`), so a cell at the page's edge needs
/// the next page's.
const terrainPageBorder = 1;

/// The texels along the terrain's texture of a page of [cells], from west to
/// east: one a cell, [terrainPageBorder] included.
int terrainPageWidth(CellRect cells) =>
    pageWidth(cells) + 2 * terrainPageBorder;

/// The texels along the terrain's texture of a page of [cells], from north
/// to south: one a cell, [terrainPageBorder] included.
int terrainPageHeight(CellRect cells) =>
    pageHeight(cells) + 2 * terrainPageBorder;

/// The terrain of the page of [cells] as the pixels of its texture: red,
/// green, blue and alpha, a byte each, row by row from the north-west. The
/// texture holds the [terrainPageBorder] cells round the page too; past the
/// map's edge, the nearest cell of the map. A cell has the colour of its
/// terrain (`terrainColors`, grey for any other), as it is: the material
/// multiplies it by the slope's shade of the tile's vertices. Its alpha is
/// the terrain's [drawOrderByte], which the material needs to draw the
/// ground on the diagonal.
Uint8List terrainPagePixels(MapData map, CellRect cells) {
  final names = map.spec.terrainIndex;
  final palette = Uint8List(names.length * 4);
  for (final (i, name) in names.indexed) {
    final (red, green, blue) = terrainColors[name] ?? (0.5, 0.5, 0.5);
    palette
      ..[i * 4] = (red * 255).round()
      ..[i * 4 + 1] = (green * 255).round()
      ..[i * 4 + 2] = (blue * 255).round()
      ..[i * 4 + 3] = drawOrderByte(name);
  }
  const border = terrainPageBorder;
  final pixels = Uint8List(
    terrainPageWidth(cells) * terrainPageHeight(cells) * 4,
  );
  var at = 0;
  for (var y = cells.y0 - border; y <= cells.y1 + border; y++) {
    final row = y.clamp(0, map.depth - 1) * map.width;
    for (var x = cells.x0 - border; x <= cells.x1 + border; x++) {
      final terrain = map.terrain[row + x.clamp(0, map.width - 1)] * 4;
      pixels.setRange(at, at += 4, palette, terrain);
    }
  }
  return pixels;
}

/// What a cell of [level] keeps of its colour under the fog (MAP-33), as the
/// byte of the fog's texture: 255 keeps it all, and the material fades the
/// rest to `FogShade.tint`.
int fogKeepsByte(FogLevel level) => switch (level) {
  FogLevel.lit => 255,
  FogLevel.seen => (FogShade.seenKeeps * 255).round(),
  FogLevel.never => (FogShade.neverKeeps * 255).round(),
};

/// The fog over the page of [cells] as the pixels of its texture, written
/// into [into] (four bytes a cell, the north-west cell first): the red byte
/// of a cell is its [fogKeepsByte], the only one the material reads. Gives
/// back the part of [into] that was written, which is the whole texture.
Uint8List fogPagePixels(FogModel fog, CellRect cells, Uint8List into) {
  final keeps = [for (final level in FogLevel.values) fogKeepsByte(level)];
  final levels = fog.levels;
  var at = 0;
  for (var y = cells.y0; y <= cells.y1; y++) {
    final row = y * fog.width;
    for (var x = cells.x0; x <= cells.x1; x++) {
      into[at] = keeps[levels[row + x]];
      at += 4;
    }
  }
  return Uint8List.sublistView(into, 0, at);
}

/// Whether the fog over the page of [cells] differs between [before] and
/// [after]: a page it does not change keeps its texture.
bool fogPageChanged(FogModel before, FogModel after, CellRect cells) {
  if (identical(before, after)) return false;
  final was = before.levels;
  final now = after.levels;
  for (var y = cells.y0; y <= cells.y1; y++) {
    final row = y * after.width;
    for (var i = row + cells.x0; i <= row + cells.x1; i++) {
      if (was[i] != now[i]) return true;
    }
  }
  return false;
}
