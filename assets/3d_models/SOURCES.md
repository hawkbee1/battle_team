# 3D models: sources and credits

The models of this folder are lightened copies of the sources in `assets_src/3d_models/`. Each downloaded one keeps its `license.txt`. The Sketchfab ones are under CC-BY 4.0 (http://creativecommons.org/licenses/by/4.0/): the author must be credited. The toon soldier, the kit's buildings and the statues are CC0 (https://creativecommons.org/publicdomain/zero/1.0/): no credit is asked, it is given here anyway.

| Source folder | Title | Author | Link |
|---|---|---|---|
| `concept_tank` | Concept tank | joshopel | https://sketchfab.com/3d-models/concept-tank-950ad9be4a294af782261abf2a49a638 |
| `hcr2_tank` | HCR2 Tank | oakar258 | https://sketchfab.com/3d-models/hcr2-tank-7d25a2554ef744e6a002fa20dc0ea706 |
| `soldier` | Soldier | Vr-cvantorium | https://sketchfab.com/3d-models/soldier-6746867266f04bf5aed3b4f0a6df278c |
| `stylized_pine_tree` | Stylized Pine Tree Tree | Batuhan13 | https://sketchfab.com/3d-models/stylized-pine-tree-tree-deadcadc915545a7b4701dbe6eb419e8 |
| `flow_tree` | Flow Tree | Xillute \| Dev | https://sketchfab.com/3d-models/flow-tree-b86cb2d3819546bda2d82c4936d2b927 |
| `low_poly_building` | Low Poly Building | tedpermana | https://sketchfab.com/3d-models/low-poly-building-f943ba2828a64b7d858ee6e4bdacedc6 |
| `toon_soldier` | Character_Soldier, Toon Shooter Game Kit (CC0) | Quaternius | https://quaternius.com/packs/toonshootergamekit.html |
| `toon_shooter_kit` | Structure_1 to _4, Container_Long, Container_Small, WaterTank_Platform, Pipes, Toon Shooter Game Kit (CC0) | Quaternius | https://quaternius.com/packs/toonshootergamekit.html |
| `zeus_artemision` | Zeus or Poseidon from the Artemision (CC0) | SMK – National Gallery of Denmark | https://sketchfab.com/3d-models/zeus-or-poseidon-from-the-artemision-d4876aa609304682945145debedfc77e |
| `graf_salm` | Graf Salm (CC0) | noe-3d.at | https://sketchfab.com/3d-models/graf-salm-db96e43147a54ef881aca1549435481e |
| `doryphoros` | Doryphoros (The Spear Bearer) (CC0) | SMK – National Gallery of Denmark | https://sketchfab.com/3d-models/doryphoros-the-spear-bearer-2b213f98afa742a5880af130b4d4eddc |

A statue's source folder keeps only the geometry of the download (`statue.glb`, made by `tool/models/statue.mjs source`): the scans weigh 6 to 130 MB with their textures, which the statues do not use.

The armies, `worm` and `spider`, were made by the designer of Battle Team and given on 2026-12-04 and 2026-12-05 as OBJ files. Only their scout and jeep are drawn.

Every model here was changed from its source: fewer triangles, smaller or no textures. All are static but `toon_soldier_near.glb`, which keeps its skeleton and three animations. `tool/models/build.sh` rebuilds them all.

| File | Source folder |
|---|---|
| `tree_pine_near.glb` | `stylized_pine_tree` |
| `tree_flow_near.glb` | `flow_tree` |
| `toon_soldier_near.glb`, `toon_soldier_far.glb` | `toon_soldier/Character_Soldier.gltf` |
| `vehicle_near.glb`, `vehicle_far.glb` | `concept_tank` |
| `vehicle_hcr2_near.glb` | `hcr2_tank` |
| `hq_near.glb` | `low_poly_building` |
| `kit_<model>_near.glb`, `kit_<model>_far.glb` (a box in the model's main colour), for the eight kit models | `toon_shooter_kit/<Model>.gltf` |
| `statue_<statue>_near.glb`, `statue_<statue>_far.glb`, for the three statues | `<statue>/statue.glb` |
| `worms_<unit>_near.glb`, `worms_<unit>_far.glb`, for the scout and the jeep | `worm/worm_<unit>.obj` |
| `spiders_<unit>_near.glb`, `spiders_<unit>_far.glb`, for the scout and the jeep | `spider/<unit>.obj` |
