import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, describe, test } from 'node:test';
import { getBounds } from '@gltf-transform/functions';
import { countParts, countTriangles, makeIO } from '../common.mjs';
import { boxDocument } from '../kit.mjs';
import { STATUE_WHITE, buildStatue, geometryOnly, smoothNormals } from '../statue.mjs';
import { gridDocument } from './helpers.mjs';

const dir = mkdtempSync(join(tmpdir(), 'bt-statue-'));
const statue = new URL('../statue.mjs', import.meta.url).pathname;
const inspect = new URL('../inspect.mjs', import.meta.url).pathname;
const source = new URL(
  '../../../assets_src/3d_models/zeus_artemision/statue.glb',
  import.meta.url,
).pathname;
let io;

before(async () => {
  io = await makeIO();
});
after(() => rmSync(dir, { recursive: true, force: true }));

/**
 * A scan's shape: two textured grids with normals and UVs on nodes moved and
 * scaled away from the origin, one with a material using an extension.
 */
function scanLike() {
  const { document, primitive, node } = gridDocument(10); // 200 triangles
  const texture = document.createTexture('skin').setImage(new Uint8Array(8)).setMimeType('image/png');
  primitive.setMaterial(
    document.createMaterial('bronze').setBaseColorFactor([0.5, 0.3, 0.1, 1]).setBaseColorTexture(texture),
  );
  node.setTranslation([5, 3, -2]).setScale([2, 2, 2]);
  const second = gridDocument(10);
  const buffer = document.getRoot().listBuffers()[0];
  const copy = (accessor) =>
    document
      .createAccessor()
      .setType(accessor.getType())
      .setArray(accessor.getArray().slice())
      .setBuffer(buffer);
  const prim = document
    .createPrimitive()
    .setIndices(copy(second.primitive.getIndices()))
    .setAttribute('POSITION', copy(second.primitive.getAttribute('POSITION')))
    .setAttribute('NORMAL', copy(second.primitive.getAttribute('NORMAL')))
    .setAttribute('TEXCOORD_0', copy(second.primitive.getAttribute('TEXCOORD_0')))
    .setMaterial(document.createMaterial('stone'));
  document
    .getRoot()
    .listScenes()[0]
    .addChild(
      document
        .createNode('stone')
        .setMesh(document.createMesh('stone').addPrimitive(prim))
        .setTranslation([5, 5, -2]),
    );
  return document;
}

function onlyPrimitive(document) {
  const meshes = document.getRoot().listMeshes();
  assert.equal(meshes.length, 1);
  assert.equal(meshes[0].listPrimitives().length, 1);
  return meshes[0].listPrimitives()[0];
}

describe('statue recipe', () => {
  test('geometry only: one part, positions only, one white material, no texture', async () => {
    const document = scanLike();
    await geometryOnly(document);
    const root = document.getRoot();
    assert.equal(countParts(document), 1);
    assert.equal(countTriangles(document), 400);
    assert.deepEqual(onlyPrimitive(document).listSemantics(), ['POSITION']);
    assert.equal(root.listMaterials().length, 1);
    assert.deepEqual(root.listMaterials()[0].getBaseColorFactor(), STATUE_WHITE);
    assert.equal(root.listTextures().length, 0);
    assert.deepEqual(root.listExtensionsUsed(), []);
    // The transforms were baked: the scaled grid reaches x = 5 + 2.
    const { min, max } = getBounds(root.listScenes()[0]);
    assert.ok(Math.abs(min[0] - 5) < 1e-5 && Math.abs(max[0] - 7) < 1e-5, `${min[0]} to ${max[0]}`);
  });

  test('near: within the triangles, standing on the origin, the height asked, with normals', async () => {
    const document = scanLike();
    await buildStatue(document, { triangles: 100, height: 12, normals: true });
    assert.ok(countTriangles(document) <= 100, `${countTriangles(document)} triangles`);
    const { min, max } = getBounds(document.getRoot().listScenes()[0]);
    assert.ok(Math.abs(min[1]) < 1e-4, `stands on ${min[1]}`);
    assert.ok(Math.abs(max[1] - 12) < 1e-4, `${max[1]} tall`);
    assert.ok(Math.abs(min[0] + max[0]) < 1e-4, 'centred on x');
    assert.ok(Math.abs(min[2] + max[2]) < 1e-4, 'centred on z');
    assert.deepEqual(onlyPrimitive(document).listSemantics().sort(), ['NORMAL', 'POSITION']);
  });

  test('far: no normals, so it is shaded flat', async () => {
    const document = scanLike();
    await buildStatue(document, { triangles: 50, height: 12, normals: false });
    assert.ok(countTriangles(document) <= 50, `${countTriangles(document)} triangles`);
    assert.deepEqual(onlyPrimitive(document).listSemantics(), ['POSITION']);
  });

  test('smooth normals keep the crease of a box: three normals at each corner', () => {
    const document = boxDocument([-1, 0, -1], [1, 2, 1], [1, 1, 1]);
    const prim = onlyPrimitive(document);
    smoothNormals(document, prim);
    const normal = prim.getAttribute('NORMAL');
    assert.equal(normal.getCount(), 24);
    for (let i = 0; i < normal.getCount(); i++) {
      const n = normal.getElement(i, []);
      // Each normal is a face's own: one axis, length 1.
      assert.deepEqual(n.map((x) => Math.round(Math.abs(x))).sort(), [0, 0, 1], `${n}`);
    }
    assert.equal(countTriangles(document), 12);
  });

  test('smooth normals on a gentle surface: one per vertex, facing the faces', () => {
    const { document, primitive } = gridDocument(10);
    primitive.setAttribute('NORMAL', null);
    // The grid's bumps are steep enough to crease: make them low.
    const position = primitive.getAttribute('POSITION');
    const p = [];
    for (let i = 0; i < position.getCount(); i++) {
      position.getElement(i, p);
      position.setElement(i, [p[0], p[1], 0.05 * Math.sin(3 * p[0]) * p[1]]);
    }
    smoothNormals(document, primitive);
    const normal = primitive.getAttribute('NORMAL');
    assert.equal(normal.getCount(), 121);
    for (let i = 0; i < normal.getCount(); i++) {
      const [x, y, z] = normal.getElement(i, []);
      assert.ok(Math.abs(Math.hypot(x, y, z) - 1) < 1e-5);
      assert.ok(z > 0.5, `normal ${[x, y, z]} turned away from +z`);
    }
  });

  test('a statue source comes out within the relic budget, 12 m tall', async () => {
    const near = join(dir, 'statue_near.glb');
    const far = join(dir, 'statue_far.glb');
    execFileSync('node', [statue, source, near, far, '--triangles', '4000', '--far-triangles', '300']);
    for (const file of [near, far]) {
      const result = spawnSync('node', [inspect, file, '--budget', 'relic']);
      assert.equal(result.status, 0, result.stdout.toString());
      const document = await io.read(file);
      assert.deepEqual(document.getRoot().listExtensionsUsed(), []);
      const { min, max } = getBounds(document.getRoot().listScenes()[0]);
      assert.ok(Math.abs(max[1] - min[1] - 12) < 1e-3, `${max[1] - min[1]} tall`);
    }
  });

  test('source: a download kept as compressed geometry only', async () => {
    const download = join(dir, 'download.glb');
    const kept = join(dir, 'kept.glb');
    await io.write(download, scanLike());
    execFileSync('node', [statue, 'source', download, kept]);
    const document = await io.read(kept);
    assert.equal(countTriangles(document), 400);
    assert.equal(document.getRoot().listTextures().length, 0);
    assert.ok(
      document
        .getRoot()
        .listExtensionsUsed()
        .some((e) => e.extensionName === 'EXT_meshopt_compression'),
    );
  });

  test('inspect: a statue over 4,000 triangles is over the budget', () => {
    const big = join(dir, 'big_near.glb');
    execFileSync('node', [statue, source, big, join(dir, 'big_far.glb'), '--triangles', '9000', '--far-triangles', '300']);
    const over = spawnSync('node', [inspect, big, '--budget', 'relic']);
    assert.equal(over.status, 1);
    assert.match(over.stdout.toString(), /OVER: \d+ triangles, near budget is 4000/);
  });
});
