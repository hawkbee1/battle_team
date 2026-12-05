// Reads a Wavefront OBJ and its MTL into a glTF document, for lighten.mjs.
//
// The models the designer makes are OBJ files coloured by their materials,
// with no texture and no normal. They come out as one primitive with one
// white material, the colour of each face's material (`Kd`) in the vertex
// colours (`COLOR_0`): one draw per model, however many materials it has.
// The normals are left out: glTF readers, flutter_scene's among them, then
// shade each face flat, which is the look of these low-poly models.
//
// `up` and `front` name the model's axes as it was made (`+z`, `-y`...): the
// result is turned so that up is +Y and the front +Z, the frame of a unit.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { Document } from '@gltf-transform/core';

const AXES = {
  '+x': [1, 0, 0],
  '-x': [-1, 0, 0],
  '+y': [0, 1, 0],
  '-y': [0, -1, 0],
  '+z': [0, 0, 1],
  '-z': [0, 0, -1],
};

/** The OBJ at `path` as a document, with up on +Y and the front on +Z. */
export function readObj(path, { up = '+y', front = '+z' } = {}) {
  const u = AXES[up];
  const f = AXES[front];
  if (!u || !f || dot(u, f) !== 0) {
    throw new Error(`up ${up} and front ${front} must be two different axes`);
  }
  const r = cross(u, f);
  const positions = [];
  const faces = []; // [material, [vertex index...]]
  const colors = new Map();
  let material = null;
  for (const line of readFileSync(path, 'utf8').split('\n')) {
    const [keyword, ...rest] = line.trim().split(/\s+/);
    if (keyword === 'v') {
      const p = rest.slice(0, 3).map(Number);
      positions.push([dot(p, r), dot(p, u), dot(p, f)]);
    } else if (keyword === 'f') {
      const corners = rest.map((corner) => {
        const index = parseInt(corner.split('/')[0], 10);
        return index < 0 ? positions.length + index : index - 1;
      });
      faces.push([material, corners]);
    } else if (keyword === 'usemtl') {
      material = rest[0];
    } else if (keyword === 'mtllib') {
      for (const [name, kd] of readMtl(join(dirname(path), rest.join(' ')))) {
        colors.set(name, kd);
      }
    }
  }

  // One vertex per position and material, so that a corner shared by two
  // colours takes each.
  const vertices = new Map();
  const outPositions = [];
  const outColors = [];
  const indices = [];
  const vertexOf = (index, name) => {
    const key = `${index} ${name}`;
    let vertex = vertices.get(key);
    if (vertex === undefined) {
      vertex = vertices.size;
      vertices.set(key, vertex);
      outPositions.push(...positions[index]);
      outColors.push(...(colors.get(name) ?? [1, 1, 1]));
    }
    return vertex;
  };
  for (const [name, corners] of faces) {
    for (let k = 1; k + 1 < corners.length; k++) {
      indices.push(
        vertexOf(corners[0], name),
        vertexOf(corners[k], name),
        vertexOf(corners[k + 1], name),
      );
    }
  }

  const document = new Document();
  const buffer = document.createBuffer();
  const accessor = (type, array) =>
    document.createAccessor().setType(type).setArray(array).setBuffer(buffer);
  const white = document
    .createMaterial('vertex_colors')
    .setBaseColorFactor([1, 1, 1, 1])
    .setMetallicFactor(0)
    .setRoughnessFactor(0.7);
  const primitive = document
    .createPrimitive()
    .setMaterial(white)
    .setIndices(
      accessor(
        'SCALAR',
        vertices.size > 65535
          ? new Uint32Array(indices)
          : new Uint16Array(indices),
      ),
    )
    .setAttribute('POSITION', accessor('VEC3', new Float32Array(outPositions)))
    .setAttribute('COLOR_0', accessor('VEC3', new Float32Array(outColors)));
  const name = path.split('/').pop().replace(/\.obj$/i, '');
  const mesh = document.createMesh(name).addPrimitive(primitive);
  document.createScene().addChild(document.createNode(name).setMesh(mesh));
  return document;
}

/** The diffuse colour (`Kd`) of each material of the MTL at `path`. */
function readMtl(path) {
  const colors = new Map();
  let name = null;
  for (const line of readFileSync(path, 'utf8').split('\n')) {
    const [keyword, ...rest] = line.trim().split(/\s+/);
    if (keyword === 'newmtl') {
      name = rest[0];
      colors.set(name, [1, 1, 1]);
    } else if (keyword === 'Kd' && name !== null) {
      colors.set(name, rest.slice(0, 3).map(Number));
    }
  }
  return colors;
}

const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
