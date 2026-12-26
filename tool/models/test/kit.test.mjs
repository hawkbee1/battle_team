import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, describe, test } from 'node:test';
import { getBounds } from '@gltf-transform/functions';
import { countParts, countTriangles, makeIO } from '../common.mjs';
import { boxDocument, buildNear, mainColor } from '../kit.mjs';
import { gridDocument } from './helpers.mjs';

const dir = mkdtempSync(join(tmpdir(), 'bt-kit-'));
const kit = new URL('../kit.mjs', import.meta.url).pathname;
const inspect = new URL('../inspect.mjs', import.meta.url).pathname;
const source = new URL(
  '../../../assets_src/3d_models/toon_shooter_kit/Structure_2.gltf',
  import.meta.url,
).pathname;
const RED = [0.33, 0.05, 0.04];
const GREY = [0.27, 0.29, 0.35];
let io;

before(async () => {
  io = await makeIO();
});
after(() => rmSync(dir, { recursive: true, force: true }));

/**
 * Two grids of two colours, the red one four times the grey one's area, on
 * nodes moved and scaled away from the origin: a kit model's shape.
 */
function twoColourModel() {
  const { document, primitive, node } = gridDocument(10); // 200 triangles
  primitive.setMaterial(document.createMaterial('Red').setBaseColorFactor([...RED, 1]));
  node.setTranslation([5, 3, -2]).setScale([4, 4, 4]);
  const grey = gridDocument(10);
  // A second grid in the same document: copy its attributes over.
  const buffer = document.getRoot().listBuffers()[0];
  const copy = (accessor) =>
    document
      .createAccessor()
      .setType(accessor.getType())
      .setArray(accessor.getArray().slice())
      .setBuffer(buffer);
  const greyPrim = document
    .createPrimitive()
    .setIndices(copy(grey.primitive.getIndices()))
    .setAttribute('POSITION', copy(grey.primitive.getAttribute('POSITION')))
    .setAttribute('NORMAL', copy(grey.primitive.getAttribute('NORMAL')))
    .setAttribute('TEXCOORD_0', copy(grey.primitive.getAttribute('TEXCOORD_0')))
    .setMaterial(document.createMaterial('Grey').setBaseColorFactor([...GREY, 1]));
  const greyNode = document
    .createNode('grey')
    .setMesh(document.createMesh('grey').addPrimitive(greyPrim))
    .setTranslation([5, 3, 2])
    .setScale([2, 2, 2]);
  document.getRoot().listScenes()[0].addChild(greyNode);
  return document;
}

describe('kit recipe', () => {
  test('the main colour is the colour of the largest area', () => {
    assert.deepEqual(
      mainColor(twoColourModel()).map((c) => Number(c.toFixed(2))),
      RED,
    );
  });

  test('near: one part, colours in COLOR_0, no other attribute, on the origin', async () => {
    const document = twoColourModel();
    const color = await buildNear(document, { triangles: 300 });
    assert.deepEqual(color.map((c) => Number(c.toFixed(2))), RED);
    assert.equal(countParts(document), 1);
    assert.ok(countTriangles(document) <= 300, `${countTriangles(document)} triangles`);
    const root = document.getRoot();
    assert.equal(root.listMaterials().length, 1);
    const prim = root.listMeshes()[0].listPrimitives()[0];
    assert.deepEqual(prim.listSemantics().sort(), ['COLOR_0', 'POSITION']);
    const colours = new Set();
    const colour = prim.getAttribute('COLOR_0');
    for (let i = 0; i < colour.getCount(); i++) {
      colours.add(colour.getElement(i, []).map((c) => c.toFixed(2)).join(' '));
    }
    assert.deepEqual([...colours].sort(), ['0.27 0.29 0.35', '0.33 0.05 0.04']);
    const { min, max } = getBounds(root.listScenes()[0]);
    assert.ok(Math.abs(min[1]) < 1e-5, `stands on ${min[1]}`);
    assert.ok(Math.abs(min[0] + max[0]) < 1e-5, 'centred on x');
    assert.ok(Math.abs(min[2] + max[2]) < 1e-5, 'centred on z');
    // The scales were baked: the red grid is 4 wide.
    assert.ok(Math.abs(max[0] - min[0] - 4) < 1e-5, `${max[0] - min[0]} wide`);
  });

  test('far: a box of 12 triangles in one colour', () => {
    const document = boxDocument([-1, 0, -2], [1, 3, 2], GREY);
    assert.equal(countTriangles(document), 12);
    const { min, max } = getBounds(document.getRoot().listScenes()[0]);
    assert.deepEqual([...min, ...max], [-1, 0, -2, 1, 3, 2]);
    const colour = document.getRoot().listMeshes()[0].listPrimitives()[0].getAttribute('COLOR_0');
    for (let i = 0; i < colour.getCount(); i++) {
      assert.deepEqual(colour.getElement(i, []).map((c) => Number(c.toFixed(2))), GREY);
    }
  });

  test('a kit source comes out within the building budget', async () => {
    const near = join(dir, 'kit_near.glb');
    const far = join(dir, 'kit_far.glb');
    execFileSync('node', [kit, source, near, far, '--triangles', '1500']);
    for (const file of [near, far]) {
      const result = spawnSync('node', [inspect, file, '--budget', 'building']);
      assert.equal(result.status, 0, result.stdout.toString());
    }
    const document = await io.read(near);
    const { min, max } = getBounds(document.getRoot().listScenes()[0]);
    // Structure_2 is about 10.6 × 7.8 × 7.9 m.
    assert.ok(Math.abs(max[0] - min[0] - 10.57) < 0.05, `${max[0] - min[0]} long`);
  });

  test('inspect: a building over 1,500 triangles is over the budget', () => {
    const big = join(dir, 'big.glb');
    execFileSync('node', [kit, source, big, join(dir, 'big_far.glb'), '--triangles', '5000']);
    const over = spawnSync('node', [inspect, big, '--budget', 'building']);
    assert.equal(over.status, 1);
    assert.match(over.stdout.toString(), /OVER: \d+ triangles, near budget is 1500/);
  });
});
