import 'package:battle_map/battle_map.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('loadBundledMapIds', () {
    test(
      'M7.12 lists the maps in the assets of the app, and no other',
      () async {
        final ids = await loadBundledMapIds(rootBundle);

        expect(
          ids,
          containsAll(const [
            'saint_lo',
            'saint_lo_1km',
            'arlay',
            'charezier',
            'la_trinite',
            'vescles',
            'vieux',
            'mesnil_au_grain',
            'voiteur',
          ]),
        );
        expect(ids, isNot(contains('valley')));
        // Only a folder with its map.yaml is a map: not its tiles.
        expect(ids, isNot(contains('tiles')));
      },
    );
  });

  group('loadBuiltMapAsset', () {
    test('finds every tile of every map in the assets', () async {
      for (final id in await loadBundledMapIds(rootBundle)) {
        final spec = MapSpec.parse(
          await rootBundle.loadString('assets/maps/$id/map.yaml'),
        );
        final files = await loadBuiltMapAsset(rootBundle, id);

        expect(
          files.tiles.length,
          tilesOf(spec.width ?? 0, spec.depth ?? 0, spec.tileSize).length,
          reason: id,
        );
      }
    });
  });
}
