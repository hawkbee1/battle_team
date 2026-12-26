#!/usr/bin/env node
// The statue recipe (M7.36): a relic's statue, from a scanned cast, as a near
// and a far model in one white material.
//
//   node statue.mjs source <downloaded scene.gltf> <statue.glb>
//   node statue.mjs <statue.glb> <near> <far> --triangles N --far-triangles M
//                   [--height 12]
//
// `source` keeps what the recipe reads of a download: its positions and
// triangles, every part joined, the node transforms baked, compressed with
// meshopt (positions on 16 bits). The scans weigh 6 to 130 MB with their
// textures; the copy kept in `assets_src/3d_models/` weighs a few MB.
//
// Near: simplified to N triangles, smooth normals but where two faces meet at
// more than 60° (the edges of a base keep their crease). Far: simplified to M
// triangles, no normals, so it is shaded flat. Both stand on y = 0, their
// footprint centred on the origin, scaled to --height metres, facing +Z as the
// scans do. The plinth in its owner's colour is the game's, not the model's.
import { statSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { Logger } from '@gltf-transform/core';
import {
  clearNodeTransform,
  dedup,
  dequantize,
  flatten,
  getBounds,
  join,
  meshopt,
  prune,
  weld,
} from '@gltf-transform/functions';
import { MeshoptEncoder } from 'meshoptimizer';
import { countTriangles, makeIO, parseArgs } from './common.mjs';
import { simplifyTo } from './recipes.mjs';

/** The plaster white of the casts. */
export const STATUE_WHITE = [0.9, 0.88, 0.84, 1];

/** Faces meeting at more than this angle keep their crease. */
const CREASE_DEGREES = 60;

/**
 * Leaves [document] with its positions and triangles only, one white
 * material, no extension, every part joined into one and its node transforms
 * baked.
 */
export async function geometryOnly(document) {
  const root = document.getRoot();
  await document.transform(dequantize());
  const material = document
    .createMaterial('statue')
    .setBaseColorFactor(STATUE_WHITE)
    .setMetallicFactor(0)
    .setRoughnessFactor(0.8);
  for (const mesh of root.listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      for (const semantic of prim.listSemantics()) {
        if (semantic !== 'POSITION') prim.setAttribute(semantic, null);
      }
      prim.setMaterial(material);
    }
  }
  for (const texture of root.listTextures()) texture.dispose();
  // Meshopt and quantization are decoded on reading; the specular of a
  // material went with it.
  for (const extension of root.listExtensionsUsed()) extension.dispose();
  await document.transform(flatten());
  for (const node of root.listNodes()) {
    if (node.getMesh()) clearNodeTransform(node);
  }
  await document.transform(join(), weld(), prune(), dedup());
}

/**
 * Builds a near (with [normals]) or far model in place: simplified to
 * [triangles], standing on the origin, [height] metres tall.
 */
export async function buildStatue(document, { triangles, height, normals }) {
  await geometryOnly(document);
  await simplifyTo(document, triangles, 1);
  standOnOrigin(document, height);
  if (normals) {
    for (const mesh of document.getRoot().listMeshes()) {
      for (const prim of mesh.listPrimitives()) smoothNormals(document, prim);
    }
  }
  await document.transform(prune(), dedup());
}

/** Centres the footprint on the origin, on y = 0, [height] tall. */
function standOnOrigin(document, height) {
  const root = document.getRoot();
  const { min, max } = getBounds(root.getDefaultScene() ?? root.listScenes()[0]);
  const scale = height / (max[1] - min[1]);
  const offset = [
    (-(min[0] + max[0]) / 2) * scale,
    -min[1] * scale,
    (-(min[2] + max[2]) / 2) * scale,
  ];
  for (const node of root.listNodes()) {
    if (!node.getMesh()) continue;
    node.setTranslation(offset).setRotation([0, 0, 0, 1]).setScale([scale, scale, scale]);
    clearNodeTransform(node);
  }
}

/**
 * Gives [prim] normals: at each corner of a triangle, the sum of the
 * area-weighted normals of the triangles around that vertex that face within
 * [CREASE_DEGREES] of it. A vertex on a crease becomes one vertex per side.
 */
export function smoothNormals(document, prim) {
  const position = prim.getAttribute('POSITION');
  const indices = prim.getIndices();
  const corners = indices ? indices.getCount() : position.getCount();
  const index = (i) => (indices ? indices.getScalar(i) : i);
  const triangles = corners / 3;

  const faces = new Float64Array(triangles * 3);
  const around = Array.from({ length: position.getCount() }, () => []);
  const a = [], b = [], c = [];
  for (let t = 0; t < triangles; t++) {
    position.getElement(index(3 * t), a);
    position.getElement(index(3 * t + 1), b);
    position.getElement(index(3 * t + 2), c);
    const u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    const v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
    faces[3 * t] = u[1] * v[2] - u[2] * v[1];
    faces[3 * t + 1] = u[2] * v[0] - u[0] * v[2];
    faces[3 * t + 2] = u[0] * v[1] - u[1] * v[0];
    for (let k = 0; k < 3; k++) around[index(3 * t + k)].push(t);
  }
  const unit = (t) => {
    const n = [faces[3 * t], faces[3 * t + 1], faces[3 * t + 2]];
    const length = Math.hypot(...n) || 1;
    return n.map((x) => x / length);
  };
  const cosCrease = Math.cos((CREASE_DEGREES * Math.PI) / 180);

  const outPositions = [];
  const outNormals = [];
  const outIndices = new Uint32Array(corners);
  const seen = new Map(); // vertex and rounded normal -> new vertex
  const p = [];
  for (let t = 0; t < triangles; t++) {
    const own = unit(t);
    for (let k = 0; k < 3; k++) {
      const vertex = index(3 * t + k);
      const sum = [0, 0, 0];
      for (const f of around[vertex]) {
        const n = unit(f);
        if (n[0] * own[0] + n[1] * own[1] + n[2] * own[2] < cosCrease) continue;
        for (let i = 0; i < 3; i++) sum[i] += faces[3 * f + i];
      }
      const length = Math.hypot(...sum) || 1;
      const normal = sum.map((x) => x / length);
      const key = `${vertex}:${normal.map((x) => Math.round(x * 1000)).join(',')}`;
      let out = seen.get(key);
      if (out === undefined) {
        out = outPositions.length / 3;
        seen.set(key, out);
        outPositions.push(...position.getElement(vertex, p));
        outNormals.push(...normal);
      }
      outIndices[3 * t + k] = out;
    }
  }

  const buffer = position.getBuffer();
  const accessor = (type, array) =>
    document.createAccessor().setType(type).setArray(array).setBuffer(buffer);
  const vertices = outPositions.length / 3;
  prim
    .setAttribute('POSITION', accessor('VEC3', new Float32Array(outPositions)))
    .setAttribute('NORMAL', accessor('VEC3', new Float32Array(outNormals)))
    .setIndices(
      accessor('SCALAR', vertices < 65536 ? Uint16Array.from(outIndices) : outIndices),
    );
}

async function main() {
  const args = process.argv.slice(2);
  const io = await makeIO();
  if (args[0] === 'source') {
    const [, input, output] = args;
    if (!input || !output) usage();
    const document = await io.read(input);
    document.setLogger(new Logger(Logger.Verbosity.WARN));
    await geometryOnly(document);
    await MeshoptEncoder.ready;
    await document.transform(
      meshopt({ encoder: MeshoptEncoder, level: 'medium', quantizePosition: 16 }),
    );
    await io.write(output, document);
    console.log(
      `${output}: ${countTriangles(document)} triangles, ` +
        `${(statSync(output).size / 1e6).toFixed(1)} MB`,
    );
    return;
  }
  const { positional, options } = parseArgs(args);
  const [input, nearOut, farOut] = positional;
  const triangles = Number(options.triangles);
  const farTriangles = Number(options['far-triangles']);
  const height = Number(options.height ?? 12);
  if (!input || !nearOut || !farOut || !(triangles > 0) || !(farTriangles > 0) || !(height > 0)) {
    usage();
  }
  for (const [output, target, normals] of [
    [nearOut, triangles, true],
    [farOut, farTriangles, false],
  ]) {
    const document = await io.read(input);
    document.setLogger(new Logger(Logger.Verbosity.WARN));
    const before = countTriangles(document);
    await buildStatue(document, { triangles: target, height, normals });
    await io.write(output, document);
    const root = document.getRoot();
    const { min, max } = getBounds(root.getDefaultScene() ?? root.listScenes()[0]);
    const size = [0, 1, 2].map((i) => (max[i] - min[i]).toFixed(2)).join(' × ');
    console.log(
      `${output}: ${before} -> ${countTriangles(document)} triangles, ` +
        `${Math.round(statSync(output).size / 1000)} KB, ${size} m`,
    );
  }
}

function usage() {
  console.error(
    'usage: statue.mjs source <scene.gltf> <statue.glb>\n' +
      '       statue.mjs <statue.glb> <near> <far> --triangles N --far-triangles M [--height 12]',
  );
  process.exit(2);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) await main();
