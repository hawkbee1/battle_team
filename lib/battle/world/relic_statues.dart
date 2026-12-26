// Which statue a relic is drawn as (M7.36), kept apart from the GPU code so
// it is tested.

/// The statues a relic can be (RELIC-01, the designer's pick of
/// 2026-12-26): their names in `assets/3d_models/statue_<name>_near.glb`
/// and `_far.glb`, each 12 m tall, standing on the origin, facing +Z.
const relicStatueNames = ['zeus_artemision', 'graf_salm', 'doryphoros'];

/// The plinth a statue stands on: a cylinder this wide (radius, metres),
/// which the feet of each statue fit on...
const plinthRadiusM = 3.0;

/// ...and this tall (metres), in its owner's colour (`teamColor`).
const plinthHeightM = 2.0;

/// How far from the eye a statue is drawn with its near model, in metres;
/// beyond, with its far one.
const statueNearM = 300.0;

/// The statue of the relic [relicId], among [relicStatueNames], the same on
/// every load and for every player (Q-REL-21, assumed): the relics the host
/// numbers (`relic-1`, `relic-2`…) take the statues in turn; any other id
/// picks one by a hash of its characters.
String relicStatueOf(String relicId) {
  final number = int.tryParse(RegExp(r'\d+$').stringMatch(relicId) ?? '');
  final index = number != null && number > 0 ? number - 1 : _hash(relicId);
  return relicStatueNames[index % relicStatueNames.length];
}

/// FNV-1a over [text]'s code units: unlike `String.hashCode`, the same on
/// every platform. The product by the prime (2²⁴ + 0x193) is made in two
/// parts so that it stays under 2⁵³, exact on the web too.
int _hash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    final mixed = hash ^ unit;
    hash = (((mixed << 24) & 0xFFFFFFFF) + mixed * 0x193) & 0xFFFFFFFF;
  }
  return hash;
}
