import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, describe, test } from 'node:test';
import { Document } from '@gltf-transform/core';
import { getBounds } from '@gltf-transform/functions';
import { KEPT_ANIMATIONS, KEPT_WEAPONS, poseAt } from '../character.mjs';
import {
  countParts,
  HAND_BONE,
  makeIO,
  riggedTriangles,
  weaponNodes,
} from '../common.mjs';
import { gridDocument } from './helpers.mjs';

const dir = mkdtempSync(join(tmpdir(), 'bt-character-'));
const character = new URL('../character.mjs', import.meta.url).pathname;
const inspect = new URL('../inspect.mjs', import.meta.url).pathname;
const source = new URL(
  '../../../assets_src/3d_models/toon_soldier/Character_Soldier.gltf',
  import.meta.url,
).pathname;
const nearPath = join(dir, 'toon_soldier_near.glb');
// The source's rest pose, a T-pose, is 2.73 wide. Posed in Idle the arms
// come down: the baked far model (1.41 wide) stays well under 70 % of it.
const T_POSE_WIDTH = 2.73;
const POSED_WIDTH_SHARE = 0.7;
const farPath = join(dir, 'toon_soldier_far.glb');
let io;
let near;
let far;

before(async () => {
  io = await makeIO();
  execFileSync('node', [
    character,
    source,
    nearPath,
    farPath,
    '--triangles',
    '3000',
    '--far-triangles',
    '150',
  ]);
  near = await io.read(nearPath);
  far = await io.read(farPath);
});
after(() => rmSync(dir, { recursive: true, force: true }));

describe('the toon soldier near', () => {
  test('keeps only the five weapons and the three animations', () => {
    const weapons = weaponNodes(near).map((node) => node.getName());
    assert.deepEqual(weapons.sort(), [...KEPT_WEAPONS].sort());
    const animations = near.getRoot().listAnimations().map((a) => a.getName());
    assert.deepEqual(animations.sort(), [...KEPT_ANIMATIONS].sort());
  });

  test('stays skinned, the weapons held by the hand', () => {
    const root = near.getRoot();
    assert.equal(root.listSkins().length, 1);
    const body = root.listNodes().find((node) => node.getSkin());
    for (const prim of body.getMesh().listPrimitives()) {
      assert.ok(prim.getAttribute('JOINTS_0'));
      assert.ok(prim.getAttribute('WEIGHTS_0'));
    }
    for (const weapon of weaponNodes(near)) {
      assert.equal(weapon.getParentNode().getName(), HAND_BONE);
    }
  });

  test('keeps Character_Main, the material that takes the team colour', () => {
    const names = near.getRoot().listMaterials().map((m) => m.getName());
    assert.ok(names.includes('Character_Main'));
  });

  test('is within its budget, counted with its largest weapon', () => {
    assert.ok(riggedTriangles(near) <= 3000, `${riggedTriangles(near)}`);
    const result = spawnSync('node', [
      inspect,
      nearPath,
      '--budget',
      'soldier_rigged',
    ]);
    assert.equal(result.status, 0, result.stdout.toString());
  });
});

describe('the toon soldier far', () => {
  test('is narrower than the T-pose and has no weapon node', () => {
    const root = far.getRoot();
    const { min, max } = getBounds(root.listScenes()[0]);
    assert.ok(
      max[0] - min[0] < T_POSE_WIDTH * POSED_WIDTH_SHARE,
      `${max[0] - min[0]} wide`,
    );
    assert.ok(max[1] - min[1] > 1.5, `${max[1] - min[1]} tall`);
    assert.equal(weaponNodes(far).length, 0);
    assert.equal(root.listSkins().length, 0);
    assert.equal(root.listAnimations().length, 0);
  });

  test('is within the far budget, one part', () => {
    assert.equal(countParts(far), 1);
    const result = spawnSync('node', [
      inspect,
      farPath,
      '--budget',
      'soldier_rigged',
    ]);
    assert.equal(result.status, 0, result.stdout.toString());
  });
});

describe('poseAt', () => {
  function animated(interpolation, path = 'translation', type = 'VEC3') {
    const document = new Document();
    const buffer = document.createBuffer();
    const accessor = (type, array) =>
      document.createAccessor().setType(type).setArray(array).setBuffer(buffer);
    const node = document.createNode('bone');
    document.createScene().addChild(node);
    const values =
      type === 'VEC4'
        ? [0, 0, 0, 1, 0, 1, 0, 0]
        : interpolation === 'CUBICSPLINE'
          ? [9, 9, 9, 1, 2, 3, 9, 9, 9, 9, 9, 9, 4, 5, 6, 9, 9, 9]
          : [1, 2, 3, 4, 5, 6];
    const sampler = document
      .createAnimationSampler()
      .setInterpolation(interpolation)
      .setInput(accessor('SCALAR', new Float32Array([0, 1])))
      .setOutput(accessor(type, new Float32Array(values)));
    document
      .createAnimation('Idle')
      .addSampler(sampler)
      .addChannel(
        document
          .createAnimationChannel()
          .setSampler(sampler)
          .setTargetNode(node)
          .setTargetPath(path),
      );
    return { document, node };
  }

  test('sets each moved node to its first keyframe', () => {
    const { document, node } = animated('LINEAR');
    poseAt(document, 'Idle');
    assert.deepEqual(node.getTranslation(), [1, 2, 3]);
  });

  test('reads the value of a cubic spline, between its tangents', () => {
    const { document, node } = animated('CUBICSPLINE');
    poseAt(document, 'Idle', 1);
    assert.deepEqual(node.getTranslation(), [4, 5, 6]);
  });

  test('sets a rotation and a scale too', () => {
    const turned = animated('LINEAR', 'rotation', 'VEC4');
    poseAt(turned.document, 'Idle', 1);
    assert.deepEqual(turned.node.getRotation(), [0, 1, 0, 0]);

    const scaled = animated('LINEAR', 'scale');
    poseAt(scaled.document, 'Idle');
    assert.deepEqual(scaled.node.getScale(), [1, 2, 3]);
  });

  test('refuses an animation the model does not have', () => {
    const { document } = animated('LINEAR');
    assert.throws(() => poseAt(document, 'Run'), /no animation "Run"/);
  });
});

test('riggedTriangles counts the body and only the largest weapon', () => {
  const { document, mesh } = gridDocument(2); // 8 triangles
  const hand = document.createNode(HAND_BONE);
  document.getRoot().listScenes()[0].addChild(hand);
  const body = mesh.listPrimitives()[0];
  const oneTriangle = body
    .clone()
    .setIndices(body.getIndices().clone().setArray(new Uint16Array([0, 1, 2])));
  const shovel = document.createMesh('shovel').addPrimitive(oneTriangle);
  hand.addChild(document.createNode('Shovel').setMesh(shovel));
  hand.addChild(document.createNode('AK').setMesh(mesh));
  // The body (8) and the AK (8); the shovel is smaller.
  assert.equal(riggedTriangles(document), 16);
});
