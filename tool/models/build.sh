#!/usr/bin/env bash
# Rebuilds assets/3d_models/*.glb from assets_src/3d_models/ (POC streamed-world,
# step 2). One line per row of "Which model each element uses" in
# plan/poc/streamed-world.md. Needs only Node.
#
#   tool/models/build.sh
set -euo pipefail

cd "$(dirname "$0")"
[ -d node_modules ] || npm ci --silent

src=../../assets_src/3d_models
out=../../assets/3d_models

# lighten <output> <source folder or file> <budget kind> <lighten.mjs options...>
# A folder holds a downloaded scene.gltf.
failed=0
# check <file> <budget kind>: prints what is over the budget, and fails the
# build at its end.
check() {
  node inspect.mjs "$1" --budget "$2" >/dev/null || {
    node inspect.mjs "$1" --budget "$2" | grep OVER
    failed=1
  }
}
lighten() {
  local name=$1 source=$src/$2 kind=$3
  shift 3
  [ -d "$source" ] && source=$source/scene.gltf
  node lighten.mjs "$source" "$out/$name.glb" "$@"
  check "$out/$name.glb" "$kind"
}

# Trees: both are already under 1,200 triangles, so only their textures change.
lighten tree_pine_near  stylized_pine_tree tree     --triangles 1200
lighten tree_flow_near  flow_tree          tree     --triangles 1200

# Every unit on foot: the toon soldier, skinned and animated near, baked in
# its Idle pose far (character.mjs, the rigged recipe).
node character.mjs "$src/toon_soldier/Character_Soldier.gltf" \
  "$out/toon_soldier_near.glb" "$out/toon_soldier_far.glb" \
  --triangles 3000 --far-triangles 150
check "$out/toon_soldier_near.glb" soldier_rigged
check "$out/toon_soldier_far.glb" soldier_rigged

# Vehicles: concept_tank, and hcr2_tank as the second candidate. Its tower and
# gun stay parts of their own.
lighten vehicle_near       concept_tank    vehicle  --triangles 3000
lighten vehicle_far        concept_tank    vehicle  --triangles 300 --no-textures
lighten vehicle_hcr2_near  hcr2_tank       vehicle  --triangles 3000 --no-textures \
  --keep-parts tower,gun

# HQ.
lighten hq_near         low_poly_building  hq       --triangles 3000

# Buildings and roof pieces of the Toon Shooter kit (M7.36, kit.mjs): near
# with vertex colours, far a box in the main colour.
for kit in Structure_1 Structure_2 Structure_3 Structure_4 Container_Long \
  Container_Small WaterTank_Platform Pipes; do
  name=kit_$(echo "$kit" | tr '[:upper:]' '[:lower:]')
  node kit.mjs "$src/toon_shooter_kit/$kit.gltf" \
    "$out/${name}_near.glb" "$out/${name}_far.glb" --triangles 1500
  check "$out/${name}_near.glb" building
  check "$out/${name}_far.glb" building
done

# Relics: one statue each, of three scanned casts (M7.36, statue.mjs), white,
# 12 m tall. The sources keep only the scans' geometry
# (`node statue.mjs source <downloaded scene.gltf> <folder>/statue.glb`).
for statue in zeus_artemision graf_salm doryphoros; do
  node statue.mjs "$src/$statue/statue.glb" \
    "$out/statue_${statue}_near.glb" "$out/statue_${statue}_far.glb" \
    --triangles 4000 --far-triangles 300
  check "$out/statue_${statue}_near.glb" relic
  check "$out/statue_${statue}_far.glb" relic
done

# The armies, the designer's OBJ models: worms for the first team, spiders for
# the second. Only their scout and jeep are drawn: every unit on foot is the
# toon soldier. Both are made Z up; the spiders face -Y, the worms +Y and the
# worms' jeep +X. A far spider needs 300 triangles: under 250 its legs go.
# army <army> <unit> <source file> <budget kind> <front>
army() {
  local army=$1 unit=$2 source=$3 kind=$4 front=$5
  local far=150
  [ "$kind" != infantry ] && far=300
  lighten "${army}_${unit}_near" "$source" "$kind" --triangles 3000 --up +z --front "$front"
  lighten "${army}_${unit}_far"  "$source" "$kind" --triangles "$far" --no-textures \
    --up +z --front "$front"
}
army worms scout worm/worm_scout.obj infantry +y
army worms jeep worm/worm_jeep.obj vehicle +x
army spiders scout spider/scout.obj spider -y
army spiders jeep spider/jeep.obj vehicle -y

node inspect.mjs "$out"/*.glb
exit $failed
