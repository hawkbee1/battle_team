#!/usr/bin/env node
// Brings a downloaded glTF model down to a triangle and texture budget.
//
//   node lighten.mjs <in> <out> --triangles N [--no-textures] [--texture-size 256]
//                    [--error 1] [--keep-parts name,name] [--up +z] [--front -y]
//
// <in> is a .gltf, a .glb or an .obj, <out> a .glb. An .obj is read by
// obj.mjs: one part coloured by its vertices, turned from its `--up` and
// `--front` axes (+y and +z by default) to up on +Y and the front on +Z. Both recipes end with a static model
// (a skinned source is baked in its rest pose and loses its skeleton and
// animations): the game draws models as instances, and a skinned model cannot
// be instanced (stack decision 4).
//
// With textures (near models): metalrough (flutter_scene does not read
// spec-gloss materials), weld, simplify, resize, prune, dedup. A textured
// material in alpha mode BLEND becomes MASK: cut-outs are not sorted, so they
// can be instanced.
//
// Without (far models): every vertex attribute but the position and every
// texture are dropped, then flatten, join, weld, simplify, normals, prune,
// dedup. The seams of UVs and normals are what stops the simplifier, so
// without them it goes much lower.
//
// --keep-parts names parts (case-insensitive, matched against the names of a
// mesh node and its ancestors) that join leaves as parts of their own, such as
// a tank's tower and gun; every other mesh of a no-texture model becomes one.
//
// The simplifier works per part. By default only the seams of a part stop it
// (--error 1 means no limit on the error), so the result can stay above
// --triangles; lower --error to keep the shape closer to the source.
import { statSync } from 'node:fs';
import { Logger } from '@gltf-transform/core';
import {
  dedup,
  metalRough,
  prune,
  textureCompress,
  weld,
} from '@gltf-transform/functions';
import sharp from 'sharp';
import { bakeSkins } from './bake_skins.mjs';
import { countTriangles, makeIO, parseArgs } from './common.mjs';
import { readObj } from './obj.mjs';
import { lightenWithoutTextures, simplifyTo } from './recipes.mjs';

const { positional, options } = parseArgs(process.argv.slice(2), [
  'no-textures',
]);
const [input, output] = positional;
const target = Number(options.triangles);
const textureSize = Number(options['texture-size'] ?? 256);
const error = Number(options.error ?? 1);
const noTextures = options['no-textures'] === true;
const keepParts = String(options['keep-parts'] ?? '')
  .split(',')
  .map((name) => name.trim().toLowerCase())
  .filter(Boolean);

if (!input || !output || !Number.isFinite(target) || target <= 0) {
  console.error(
    'usage: lighten.mjs <in> <out> --triangles N ' +
      '[--no-textures] [--texture-size 256] [--error 1] ' +
      '[--keep-parts name,name] [--up +z] [--front -y]',
  );
  process.exit(2);
}

const io = await makeIO();
const document = input.toLowerCase().endsWith('.obj')
  ? readObj(input, { up: options.up, front: options.front })
  : await io.read(input);
document.setLogger(new Logger(Logger.Verbosity.WARN));
const before = countTriangles(document);

bakeSkins(document);

if (noTextures) {
  await lightenWithoutTextures(document, { triangles: target, error, keepParts });
} else {
  const specGloss = document
    .getRoot()
    .listExtensionsUsed()
    .some((e) => e.extensionName === 'KHR_materials_pbrSpecularGlossiness');
  if (specGloss) await document.transform(metalRough());
  await document.transform(weld());
  await simplifyTo(document, target, error);
  blendToMask(document);
  await document.transform(
    textureCompress({
      encoder: sharp,
      resize: [textureSize, textureSize],
    }),
    prune(),
    dedup(),
  );
}

await io.write(output, document);
console.log(
  `${output}: ${before} -> ${countTriangles(document)} triangles, ` +
    `${Math.round(statSync(output).size / 1000)} KB`,
);

function blendToMask(doc) {
  for (const material of doc.getRoot().listMaterials()) {
    if (material.getAlphaMode() === 'BLEND' && material.getBaseColorTexture()) {
      material.setAlphaMode('MASK').setAlphaCutoff(0.5);
    }
  }
}
