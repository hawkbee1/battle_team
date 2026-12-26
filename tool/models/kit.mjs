#!/usr/bin/env node
// The kit recipe (M7.36): a building of the Toon Shooter kit as a near model
// and a far box.
//
//   node kit.mjs <in> <near> <far> --triangles N
//
// The kit's models have no texture, one flat colour per material. Near: each
// material's colour goes into the vertex colours (`COLOR_0`), every other
// attribute goes (normals too: without them a glTF reader shades each face
// flat, the kit's look), one white material for all, the node transforms are
// baked, then join, weld and simplify to N triangles. The model is moved so
// that its footprint is centred on the origin and it stands on y = 0: the game
// scales and turns it onto a building's outline.
//
// Far: a box of the near model's bounds in its main colour, the colour of the
// largest area of the source.
import { statSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { Document, Logger } from '@gltf-transform/core';
import {
  clearNodeTransform,
  dedup,
  flatten,
  getBounds,
  join,
  prune,
  weld,
} from '@gltf-transform/functions';
import { countTriangles, makeIO, parseArgs } from './common.mjs';
import { simplifyTo } from './recipes.mjs';

/** The one material of a kit model, as `obj.mjs` makes it. */
function vertexColorMaterial(document) {
  return document
    .createMaterial('vertex_colors')
    .setBaseColorFactor([1, 1, 1, 1])
    .setMetallicFactor(0)
    .setRoughnessFactor(0.7);
}

/**
 * The colour of the largest area of [document], from its materials' base
 * colours, before any change.
 */
export function mainColor(document) {
  const areas = new Map();
  const scene = document.getRoot().getDefaultScene() ?? document.getRoot().listScenes()[0];
  scene.traverse((node) => {
    const mesh = node.getMesh();
    if (!mesh) return;
    const scale = node.getWorldMatrix();
    for (const prim of mesh.listPrimitives()) {
      const color = (prim.getMaterial()?.getBaseColorFactor() ?? [1, 1, 1, 1]).slice(0, 3);
      const key = color.join(',');
      areas.set(key, (areas.get(key) ?? 0) + primitiveArea(prim, scale));
    }
  });
  let best = null;
  let bestArea = -1;
  for (const [key, area] of areas) {
    if (area > bestArea) {
      best = key;
      bestArea = area;
    }
  }
  return best === null ? [1, 1, 1] : best.split(',').map(Number);
}

/** The near model, built in place. Returns the main colour of the source. */
export async function buildNear(document, { triangles }) {
  const color = mainColor(document);
  const material = vertexColorMaterial(document);
  for (const mesh of document.getRoot().listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      const rgb = (prim.getMaterial()?.getBaseColorFactor() ?? [1, 1, 1, 1]).slice(0, 3);
      const count = prim.getAttribute('POSITION').getCount();
      const colors = new Float32Array(count * 3);
      for (let i = 0; i < count; i++) colors.set(rgb, i * 3);
      for (const semantic of prim.listSemantics()) {
        if (semantic !== 'POSITION') prim.setAttribute(semantic, null);
      }
      prim
        .setAttribute(
          'COLOR_0',
          document
            .createAccessor()
            .setType('VEC3')
            .setArray(colors)
            .setBuffer(prim.getAttribute('POSITION').getBuffer()),
        )
        .setMaterial(material);
    }
  }
  await document.transform(flatten());
  for (const node of document.getRoot().listNodes()) {
    if (node.getMesh()) clearNodeTransform(node);
  }
  await document.transform(join(), weld());
  await simplifyTo(document, triangles, 1);
  standOnOrigin(document);
  await document.transform(prune(), dedup());
  return color;
}

/** A box of [min] to [max], 12 triangles of [color], one white material. */
export function boxDocument(min, max, color) {
  const document = new Document();
  const buffer = document.createBuffer();
  const positions = [];
  for (let i = 0; i < 8; i++) {
    positions.push(
      i & 1 ? max[0] : min[0],
      i & 2 ? max[1] : min[1],
      i & 4 ? max[2] : min[2],
    );
  }
  // Each face counter-clockwise seen from outside.
  const faces = [
    [0, 4, 6, 2], // -x
    [1, 3, 7, 5], // +x
    [0, 1, 5, 4], // -y
    [2, 6, 7, 3], // +y
    [0, 2, 3, 1], // -z
    [4, 5, 7, 6], // +z
  ];
  const indices = faces.flatMap(([a, b, c, d]) => [a, b, c, a, c, d]);
  const accessor = (type, array) =>
    document.createAccessor().setType(type).setArray(array).setBuffer(buffer);
  const primitive = document
    .createPrimitive()
    .setMaterial(vertexColorMaterial(document))
    .setIndices(accessor('SCALAR', new Uint16Array(indices)))
    .setAttribute('POSITION', accessor('VEC3', new Float32Array(positions)))
    .setAttribute(
      'COLOR_0',
      accessor('VEC3', new Float32Array(Array.from({ length: 8 }, () => color).flat())),
    );
  const mesh = document.createMesh('box').addPrimitive(primitive);
  document.createScene().addChild(document.createNode('box').setMesh(mesh));
  return document;
}

/** Moves the model so its footprint is centred on the origin, on y = 0. */
function standOnOrigin(document) {
  const scene = document.getRoot().getDefaultScene() ?? document.getRoot().listScenes()[0];
  const { min, max } = getBounds(scene);
  const offset = [-(min[0] + max[0]) / 2, -min[1], -(min[2] + max[2]) / 2];
  for (const node of document.getRoot().listNodes()) {
    if (!node.getMesh()) continue;
    node.setTranslation(offset).setRotation([0, 0, 0, 1]).setScale([1, 1, 1]);
    clearNodeTransform(node);
  }
}

function primitiveArea(prim, matrix) {
  const position = prim.getAttribute('POSITION');
  if (!position) return 0;
  const indices = prim.getIndices();
  const count = indices ? indices.getCount() : position.getCount();
  const index = (i) => (indices ? indices.getScalar(i) : i);
  const point = (i) => transform(matrix, position.getElement(index(i), []));
  let area = 0;
  for (let i = 0; i + 2 < count; i += 3) {
    const [a, b, c] = [point(i), point(i + 1), point(i + 2)];
    const u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
    const v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
    const n = [
      u[1] * v[2] - u[2] * v[1],
      u[2] * v[0] - u[0] * v[2],
      u[0] * v[1] - u[1] * v[0],
    ];
    area += Math.hypot(...n) / 2;
  }
  return area;
}

function transform(m, [x, y, z]) {
  return [
    m[0] * x + m[4] * y + m[8] * z + m[12],
    m[1] * x + m[5] * y + m[9] * z + m[13],
    m[2] * x + m[6] * y + m[10] * z + m[14],
  ];
}

async function main() {
  const { positional, options } = parseArgs(process.argv.slice(2));
  const [input, nearOut, farOut] = positional;
  const triangles = Number(options.triangles);
  if (!input || !nearOut || !farOut || !(triangles > 0)) {
    console.error('usage: kit.mjs <in> <near> <far> --triangles N');
    process.exit(2);
  }
  const io = await makeIO();
  const document = await io.read(input);
  document.setLogger(new Logger(Logger.Verbosity.WARN));
  const before = countTriangles(document);
  const color = await buildNear(document, { triangles });
  await io.write(nearOut, document);
  const scene = document.getRoot().getDefaultScene() ?? document.getRoot().listScenes()[0];
  const { min, max } = getBounds(scene);
  await io.write(farOut, boxDocument(min, max, color));
  const size = [0, 1, 2].map((i) => (max[i] - min[i]).toFixed(2)).join(' × ');
  console.log(
    `${nearOut}: ${before} -> ${countTriangles(document)} triangles, ` +
      `${Math.round(statSync(nearOut).size / 1000)} KB, ${size} m; ` +
      `far box in ${color.map((c) => c.toFixed(2)).join(' ')}`,
  );
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) await main();
