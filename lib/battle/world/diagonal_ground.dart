// The ground drawn on the diagonal (M7 Issue 35): roads, rivers and shores
// that run at an angle across the grid of cells are drawn as straight edges
// instead of stairs. The cells do not change, only their drawing: a corner of
// a cell can show the terrain of its neighbours.
//
// This is the reference of the rule. The ground's material
// (`assets/materials/ground.fmat`) does the same per fragment on the GPU.

/// Where a terrain stands in the drawing order: where two terrains touch
/// only by a corner, the one with the higher order is drawn across it.
/// Water (rivers, lakes) first, then roads, then town streets, then every
/// other terrain.
int terrainDrawOrder(String terrain) => switch (terrain) {
  'river' || 'lake' => 3,
  'road' => 2,
  'town_street' => 1,
  _ => 0,
};

/// The terrain drawn at the point ([x], [y]) of [cells], the terrain of each
/// cell row by row from the north, in cells: cell (i, j) spans i to i + 1
/// eastwards and j to j + 1 southwards. A cell outside the grid is the
/// nearest one inside it.
///
/// A point keeps its cell's terrain, except in the triangle cut off a corner
/// from the middle of one side to the middle of the next (1/8 of the cell),
/// which shows the terrain of the two side neighbours there ([cornerTerrain]).
String groundTerrainAt(List<List<String>> cells, double x, double y) {
  final i = x.floor();
  final j = y.floor();
  final east = x - i;
  final south = y - j;
  final dx = east < 0.5 ? -1 : 1;
  final dy = south < 0.5 ? -1 : 1;
  final fromCornerX = dx < 0 ? east : 1 - east;
  final fromCornerY = dy < 0 ? south : 1 - south;
  final own = _at(cells, i, j);
  if (fromCornerX + fromCornerY >= 0.5) return own;
  return cornerTerrain(cells, i, j, dx, dy) ?? own;
}

/// The terrain the corner of cell ([x], [y]) towards ([dx], [dy]) (each -1
/// or 1) is drawn with, or null when it keeps the cell's own.
///
/// - The two side neighbours at the corner agree on a terrain other than the
///   cell's: that terrain is cut in.
/// - **Saddle:** when the diagonal neighbour is the cell's own terrain, the
///   corner is cut only if the side terrain is drawn over the cell's
///   ([terrainDrawOrder]). So a band one cell wide on the diagonal stays one
///   band, and the other terrain is the one split.
/// - **Square corners:** a step of a stair has one of its flanks, the cells
///   beside the corner's two side neighbours, of another terrain than the
///   sides. When both flanks are the side terrain too, the corner is the
///   inner or outer corner of a square shape, such as where roads meet at
///   right angles or the corner of a lake, and it stays square.
String? cornerTerrain(List<List<String>> cells, int x, int y, int dx, int dy) {
  final own = _at(cells, x, y);
  final side = _at(cells, x + dx, y);
  if (side == own || _at(cells, x, y + dy) != side) return null;
  if (_at(cells, x + dx, y + dy) == own &&
      terrainDrawOrder(side) <= terrainDrawOrder(own)) {
    return null;
  }
  if (_at(cells, x + dx, y - dy) == side &&
      _at(cells, x - dx, y + dy) == side) {
    return null;
  }
  return side;
}

String _at(List<List<String>> cells, int x, int y) {
  final row = cells[y.clamp(0, cells.length - 1)];
  return row[x.clamp(0, row.length - 1)];
}
