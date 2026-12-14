#!/usr/bin/env node
// The rigged recipe (POC streamed-world, step 2), for the toon soldier: a
// skinned, animated near model and a baked far one.
//
//   node character.mjs <in> <near> <far> --triangles N --far-triangles M
//
// Near: only the weapons and the animations the game uses are kept; the
// texture coordinates and the vertex colours go (the kit has no texture and
// its colours are white), then each mesh is simplified by the same ratio,
// `JOINTS_0` and `WEIGHTS_0` kept, until one unit draws at most N triangles
// with its largest weapon (`riggedTriangles`); normals are computed again.
// lighten.mjs is not used: it bakes skins.
//
// Far: the skeleton is set in frame 0 of `Idle` (never the rest pose, a
// T-pose), the weapons go, the skin is baked (`bakeSkins`), and the model is
// lightened by the no-texture recipe to M triangles.
import { statSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { Logger } from '@gltf-transform/core';
import { dedup, normals, prune, weld } from '@gltf-transform/functions';
import { bakeSkins } from './bake_skins.mjs';
import {
  countTriangles,
  makeIO,
  parseArgs,
  riggedTriangles,
  weaponNodes,
} from './common.mjs';
import { lightenWithoutTextures, simplifyTo } from './recipes.mjs';

/** The weapons the game shows, by the weapon types they stand for. */
export const KEPT_WEAPONS = [
  'AK',
  'SMG',
  'RocketLauncher',
  'GrenadeLauncher',
  'Shovel',
];

/** The animations the game plays. */
export const KEPT_ANIMATIONS = ['Idle', 'Run', 'Run_Gun'];

/** The pose the far model is baked in. */
export const FAR_POSE = 'Idle';

/** Drops every weapon and every animation not in [weapons] and [animations]. */
export function keepOnly(document, { weapons, animations }) {
  for (const node of weaponNodes(document)) {
    if (!weapons.includes(node.getName())) node.dispose();
  }
  for (const animation of document.getRoot().listAnimations()) {
    if (animations.includes(animation.getName())) continue;
    disposeAnimation(animation);
  }
}

/** Removes every vertex attribute but those of [kept]. */
export function keepAttributes(document, kept) {
  for (const mesh of document.getRoot().listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      for (const semantic of prim.listSemantics()) {
        if (!kept.includes(semantic)) prim.setAttribute(semantic, null);
      }
    }
  }
}

/**
 * Sets every node [animation] moves to its keyframe [frame]: the pose a
 * skin is baked in.
 */
export function poseAt(document, animation, frame = 0) {
  const found = document
    .getRoot()
    .listAnimations()
    .find((a) => a.getName() === animation);
  if (!found) throw new Error(`no animation "${animation}"`);
  for (const channel of found.listChannels()) {
    const node = channel.getTargetNode();
    const path = channel.getTargetPath();
    const sampler = channel.getSampler();
    const output = sampler.getOutput();
    // A cubic spline keeps an in-tangent, the value and an out-tangent per
    // keyframe.
    const index =
      sampler.getInterpolation() === 'CUBICSPLINE' ? frame * 3 + 1 : frame;
    const value = output.getElement(index, []);
    switch (path) {
      case 'translation':
        node.setTranslation(value);
        break;
      case 'rotation':
        node.setRotation(value);
        break;
      case 'scale':
        node.setScale(value);
        break;
    }
  }
}

/** The near model: skinned and animated, within [triangles] per unit. */
export async function buildNear(document, { triangles }) {
  keepOnly(document, { weapons: KEPT_WEAPONS, animations: KEPT_ANIMATIONS });
  keepAttributes(document, ['POSITION', 'JOINTS_0', 'WEIGHTS_0']);
  await document.transform(prune(), weld());
  await simplifyTo(document, triangles, 1, riggedTriangles);
  await document.transform(normals({ overwrite: true }), prune(), dedup());
}

/** The far model: posed, unarmed, baked and lightened to [triangles]. */
export async function buildFar(document, { triangles }) {
  poseAt(document, FAR_POSE);
  for (const weapon of weaponNodes(document)) weapon.dispose();
  bakeSkins(document);
  await lightenWithoutTextures(document, { triangles });
}

function disposeAnimation(animation) {
  // An animation keeps its keyframes alive until its channels and samplers
  // go too.
  animation.listChannels().forEach((channel) => channel.dispose());
  animation.listSamplers().forEach((sampler) => sampler.dispose());
  animation.dispose();
}

async function main() {
  const { positional, options } = parseArgs(process.argv.slice(2));
  const [input, nearOut, farOut] = positional;
  const near = Number(options.triangles);
  const far = Number(options['far-triangles']);
  if (!input || !nearOut || !farOut || !(near > 0) || !(far > 0)) {
    console.error(
      'usage: character.mjs <in> <near> <far> --triangles N --far-triangles M',
    );
    process.exit(2);
  }
  const io = await makeIO();
  for (const [output, build, triangles, count] of [
    [nearOut, buildNear, near, riggedTriangles],
    [farOut, buildFar, far, countTriangles],
  ]) {
    const document = await io.read(input);
    document.setLogger(new Logger(Logger.Verbosity.WARN));
    const before = count(document);
    await build(document, { triangles });
    await io.write(output, document);
    console.log(
      `${output}: ${before} -> ${count(document)} triangles, ` +
        `${Math.round(statSync(output).size / 1000)} KB`,
    );
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) await main();
