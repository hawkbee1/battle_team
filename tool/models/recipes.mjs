// The recipes shared by lighten.mjs and character.mjs (POC streamed-world,
// step 2).
import {
  dedup,
  flatten,
  join,
  normals,
  prune,
  simplify,
  weld,
} from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import { countTriangles } from './common.mjs';

/**
 * The no-texture recipe (far models): every vertex attribute but the
 * position and every texture are dropped, one neutral material for all, then
 * flatten, join (but the [keepParts]), weld, simplify to [triangles],
 * normals, prune, dedup. The result is flat-shaded.
 */
export async function lightenWithoutTextures(
  document,
  { triangles, error = 1, keepParts = [] },
) {
  dropEverythingButPositions(document);
  unifyMaterials(document);
  markKeptParts(document, keepParts);
  await document.transform(
    flatten(),
    join({ filter: (node) => !node.getExtras().keep }),
    weld(),
  );
  await simplifyTo(document, triangles, error);
  await document.transform(normals({ overwrite: true }), prune(), dedup());
}

/**
 * Each pass asks every part for the same ratio, the ratio of [triangles] to
 * what [count] gives (every triangle drawn, by default). A part that its seams keep
 * from going lower leaves the others to make up for it on the next pass.
 */
export async function simplifyTo(
  doc,
  triangles,
  maxError,
  count = countTriangles,
) {
  let current = count(doc);
  for (let pass = 0; pass < 8 && current > triangles; pass++) {
    await doc.transform(
      simplify({
        simplifier: MeshoptSimplifier,
        ratio: triangles / current,
        error: maxError,
      }),
    );
    const next = count(doc);
    if (next >= current) return; // nothing left to take
    current = next;
  }
}

function dropEverythingButPositions(doc) {
  const root = doc.getRoot();
  for (const mesh of root.listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      for (const semantic of prim.listSemantics()) {
        if (semantic !== 'POSITION') prim.setAttribute(semantic, null);
      }
    }
  }
  for (const material of root.listMaterials()) {
    material
      .setBaseColorTexture(null)
      .setEmissiveTexture(null)
      .setNormalTexture(null)
      .setOcclusionTexture(null)
      .setMetallicRoughnessTexture(null);
  }
  for (const texture of root.listTextures()) texture.dispose();
}

/** Flags the mesh nodes that sit under a node named like one of `names`. */
function markKeptParts(doc, names) {
  if (names.length === 0) return;
  for (const node of doc.getRoot().listNodes()) {
    if (!node.getMesh()) continue;
    for (let n = node; n; n = n.getParentNode()) {
      const name = n.getName().toLowerCase();
      if (names.some((part) => name.includes(part))) {
        node.setExtras({ ...node.getExtras(), keep: true });
        break;
      }
    }
  }
}

/** One neutral material, so the far model is one part and one draw call. */
function unifyMaterials(doc) {
  const root = doc.getRoot();
  const material = doc
    .createMaterial('far')
    .setBaseColorFactor([1, 1, 1, 1])
    .setMetallicFactor(0)
    .setRoughnessFactor(1)
    .setAlphaMode('OPAQUE')
    .setDoubleSided(false);
  for (const mesh of root.listMeshes()) {
    for (const prim of mesh.listPrimitives()) prim.setMaterial(material);
  }
}
