/// The HQ: the building, 12 m tall and about 10 m wide, which fits inside
/// the ring of its team; its hit volume is the same (decision 248).
const ({String asset, double heightM, double widthM}) hqKind = (
  asset: 'assets/3d_models/hq_near.glb',
  heightM: 12,
  widthM: 10,
);

/// The unit types drawn as a building, by type: their model is a block a
/// shot ends on and a mark hides inside (decision 265: the HQ is a unit,
/// and its model by type is its building).
const buildingKinds = <String, ({String asset, double heightM, double widthM})>{
  'hq': hqKind,
};
