import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:battle_team/battle/world/soldier_look.dart';
import 'package:flutter_test/flutter_test.dart';

/// The JSON chunk of the GLB file at [path]: a GLB is a 12-byte header, then
/// chunks of a length, a type and their bytes, the JSON one first.
Map<String, Object?> _glbJson(String path) {
  final bytes = File(path).readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  final length = data.getUint32(12, Endian.little);
  return jsonDecode(utf8.decode(bytes.sublist(20, 20 + length)))
      as Map<String, Object?>;
}

Set<String> _names(Map<String, Object?> json, String key) => {
  for (final entry in (json[key] as List<Object?>?) ?? const <Object?>[])
    if ((entry! as Map<String, Object?>)['name'] case final String name) name,
};

void main() {
  group('the toon soldier near model', () {
    late Map<String, Object?> json;

    setUpAll(() {
      json = _glbJson('assets/3d_models/toon_soldier_near.glb');
    });

    test('M7.26 has every animation a soldier plays', () {
      expect(
        _names(json, 'animations'),
        containsAll([for (final clip in SoldierClip.values) clip.animation]),
      );
    });

    test('M7.26 has a node for every weapon a soldier holds', () {
      expect(
        _names(json, 'nodes'),
        containsAll(soldierWeaponModels.values.toSet()),
      );
    });

    test("M7.26 has the material that takes the team's colour", () {
      expect(_names(json, 'materials'), contains(soldierTeamMaterial));
    });

    test('M7.26 is skinned', () {
      expect(json['skins'], isNotEmpty);
    });
  });
}
