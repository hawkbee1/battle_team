import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, test } from 'node:test';
import { countParts, countTriangles, makeIO } from '../common.mjs';
import { readObj } from '../obj.mjs';

const dir = mkdtempSync(join(tmpdir(), 'bt-obj-'));
const lighten = new URL('../lighten.mjs', import.meta.url).pathname;
after(() => rmSync(dir, { recursive: true, force: true }));

// Z up, the front on -Y: a red quad lying on the ground and a blue triangle
// standing at the front, sharing the corner (1, -1, 0).
writeFileSync(
  join(dir, 'pair.mtl'),
  ['newmtl red', 'Kd 1 0 0', 'newmtl blue', 'Kd 0 0 1', 'newmtl plain'].join('\n'),
);
writeFileSync(
  join(dir, 'pair.obj'),
  [
    'mtllib pair.mtl',
    'v -1 -1 0',
    'v 1 -1 0',
    'v 1 1 0',
    'v -1 1 0',
    'v 0 -1 2',
    'usemtl red',
    'f 1 2 3 4',
    'usemtl blue',
    'f 1/1/1 2/2/2 -1/3/3',
    'usemtl plain',
    'f 2 3 5',
  ].join('\n'),
);

function read(options) {
  const document = readObj(join(dir, 'pair.obj'), options);
  const [primitive] = document.getRoot().listMeshes()[0].listPrimitives();
  const at = (semantic, index) =>
    primitive.getAttribute(semantic).getElement(index, []).map((x) => Math.round(x * 1e6) / 1e6 + 0);
  const corners = primitive.getIndices().getArray();
  return { document, primitive, at, corners };
}

test('readObj: one part, faces fanned into triangles, no normal', () => {
  const { document, primitive } = read({ up: '+z', front: '-y' });
  assert.equal(countParts(document), 1);
  assert.equal(countTriangles(document), 4);
  assert.deepEqual(primitive.listSemantics().sort(), ['COLOR_0', 'POSITION']);
});

test('readObj: up becomes +Y and the front +Z', () => {
  const { at, corners } = read({ up: '+z', front: '-y' });
  // The blue triangle's top, (0, -1, 2) at the front, is up and in front.
  assert.deepEqual(at('POSITION', corners[8]), [0, 2, 1]);
  // (1, 1, 0), at the back, keeps its x: the left of a model facing -Y is
  // +X, as it is of one facing +Z.
  assert.deepEqual(at('POSITION', corners[2]), [1, 0, -1]);
});

test('readObj: a front on +X is turned onto +Z, keeping right and left apart', () => {
  const { at, corners } = read({ up: '+z', front: '+x' });
  // (1, -1, 0) is in front, on the right of a model facing +X (-Y), which
  // is the right of a model facing +Z (-X).
  assert.deepEqual(at('POSITION', corners[1]), [-1, 0, 1]);
});

test('readObj: each face takes the Kd of its material, white without one', () => {
  const { at, corners } = read({ up: '+z', front: '-y' });
  assert.deepEqual(at('COLOR_0', corners[0]), [1, 0, 0]);
  assert.deepEqual(at('COLOR_0', corners[6]), [0, 0, 1]);
  // The corner shared by red and blue is a vertex of each colour.
  assert.notEqual(corners[1], corners[7]);
  assert.deepEqual(at('COLOR_0', corners[9]), [1, 1, 1]);
});

test('readObj: refuses an up and a front on one axis', () => {
  assert.throws(() => readObj(join(dir, 'pair.obj'), { up: '+z', front: '-z' }));
  assert.throws(() => readObj(join(dir, 'pair.obj'), { up: 'z', front: '-y' }));
});

test('lighten reads an OBJ: colours kept near, one white part far', async () => {
  const io = await makeIO();
  const near = join(dir, 'pair_near.glb');
  const far = join(dir, 'pair_far.glb');
  const turn = ['--up', '+z', '--front', '-y'];
  execFileSync('node', [lighten, join(dir, 'pair.obj'), near, '--triangles', '100', ...turn]);
  execFileSync('node', [
    lighten, join(dir, 'pair.obj'), far, '--triangles', '100', '--no-textures', ...turn,
  ]);
  const nearPrimitive = (await io.read(near)).getRoot().listMeshes()[0].listPrimitives()[0];
  assert.ok(nearPrimitive.getAttribute('COLOR_0'));
  const farDocument = await io.read(far);
  assert.equal(countParts(farDocument), 1);
  const farPrimitive = farDocument.getRoot().listMeshes()[0].listPrimitives()[0];
  assert.deepEqual(farPrimitive.listSemantics().sort(), ['NORMAL', 'POSITION']);
});
