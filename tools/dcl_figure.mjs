#!/usr/bin/env node
// Builds one posed, static figure out of Decentraland avatar parts (a body and wearables that
// share its skeleton), as a plain .glb that studio/import_figure.gd can turn into a figure.
// No dependencies: it reads the .glb files directly and does the skinning itself.
//
//   git clone --depth 1 --filter=blob:none --sparse https://github.com/decentraland/avatar-assets dcl
//   (cd dcl && git sparse-checkout set assets/base-avatars assets/halloween_2019 assets/wonderzone_steampunk)
//   node tools/dcl_figure.mjs --repo=dcl --recipe=tools/dcl_jekyll.json --out=/abs/jekyll_avatar.glb
//   node tools/dcl_figure.mjs --inspect=/abs/part.glb        # list a file's meshes and bones
//
// The recipe names the body, the parts and the pose:
//   { "body": "assets/base-avatars/body_shape/BaseMale/BaseMale.glb",
//     "parts": ["assets/halloween_2019/hat/Hat_TopHat01/M_Hat_TopHat01.glb", ...],
//     "hideBody": ["ubody", "lbody", "feet"],      body meshes the clothes replace, by name
//     "skip": ["mask", "eyes", "eyebrows", "mouth"], meshes or materials left out, by name
//     "pose": { "Avatar_LeftArm": [0, 0, -75], ... } }
// A pose entry turns a bone by x, y, z degrees about the figure's own axes (not the bone's), on
// top of the rest pose, which is a T-pose: an arm comes down by z (left negative, right
// positive) and swings forward by y; a forearm bends by x.
//
// The avatar assets are Apache-2.0 (Copyright 2019 Metaverse Holdings Ltd.): record them in
// CREDITS.md, and say there that they were changed.
import { readFileSync, writeFileSync } from "node:fs"
import { join } from "node:path"

const args = Object.fromEntries(process.argv.slice(2).map((a) => a.replace(/^--/, "").split(/=(.*)/s).slice(0, 2)))

// ─── glb ──────────────────────────────────────────────────────────────────────
function readGlb(file) {
  const buf = readFileSync(file)
  if (buf.readUInt32LE(0) !== 0x46546c67) throw new Error(`${file} is not a .glb`)
  const jsonLen = buf.readUInt32LE(12)
  const json = JSON.parse(buf.toString("utf8", 20, 20 + jsonLen))
  const binOff = 20 + jsonLen + 8
  const bin = buf.subarray(binOff, binOff + buf.readUInt32LE(20 + jsonLen))
  return { json, bin, file }
}

const COMPONENTS = { 5120: [1, "Int8"], 5121: [1, "UInt8"], 5122: [2, "Int16LE"], 5123: [2, "UInt16LE"], 5125: [4, "UInt32LE"], 5126: [4, "FloatLE"] }
const WIDTH = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 }
const NORMALIZE = { 5120: 127, 5121: 255, 5122: 32767, 5123: 65535 }

/** An accessor as an array of rows of numbers. `normalized` integers become 0..1. */
function accessor({ json, bin }, index) {
  const a = json.accessors[index]
  const bv = json.bufferViews[a.bufferView]
  const [size, kind] = COMPONENTS[a.componentType]
  const width = WIDTH[a.type]
  const stride = bv.byteStride || size * width
  const start = (bv.byteOffset ?? 0) + (a.byteOffset ?? 0)
  const scale = a.normalized ? 1 / NORMALIZE[a.componentType] : 1
  const read = bin[`read${kind}`].bind(bin)
  const rows = new Array(a.count)
  for (let i = 0; i < a.count; i++) {
    const row = new Array(width)
    for (let k = 0; k < width; k++) row[k] = read(start + i * stride + k * size) * scale
    rows[i] = row
  }
  return rows
}

// ─── maths: column-major 4x4, quaternions as [x, y, z, w] ─────────────────────
const IDENTITY = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
function mul(a, b) {
  const o = new Array(16)
  for (let c = 0; c < 4; c++)
    for (let r = 0; r < 4; r++) o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]
  return o
}
function compose(t, q, s) {
  const [x, y, z, w] = q
  return [
    (1 - 2 * (y * y + z * z)) * s[0], 2 * (x * y + z * w) * s[0], 2 * (x * z - y * w) * s[0], 0,
    2 * (x * y - z * w) * s[1], (1 - 2 * (x * x + z * z)) * s[1], 2 * (y * z + x * w) * s[1], 0,
    2 * (x * z + y * w) * s[2], 2 * (y * z - x * w) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0,
    t[0], t[1], t[2], 1,
  ]
}
const qmul = (a, b) => [
  a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1],
  a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0],
  a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3],
  a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2],
]
const qinv = (q) => [-q[0], -q[1], -q[2], q[3]]
/** Degrees about x, then y, then z of a fixed frame's axes turned into one rotation (three.js "XYZ"). */
function fromEuler([x, y, z]) {
  const h = Math.PI / 360
  const qx = [Math.sin(x * h), 0, 0, Math.cos(x * h)]
  const qy = [0, Math.sin(y * h), 0, Math.cos(y * h)]
  const qz = [0, 0, Math.sin(z * h), Math.cos(z * h)]
  return qmul(qmul(qx, qy), qz)
}
const point = (m, p) => [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13], m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]]
const direction = (m, p) => [m[0] * p[0] + m[4] * p[1] + m[8] * p[2], m[1] * p[0] + m[5] * p[1] + m[9] * p[2], m[2] * p[0] + m[6] * p[1] + m[10] * p[2]]

// ─── a file's nodes, posed ────────────────────────────────────────────────────
/** World matrix and world rotation of every node, with `pose` (bone name → degrees) applied. */
function worlds(json, pose) {
  const parent = new Map()
  json.nodes.forEach((n, i) => (n.children ?? []).forEach((c) => parent.set(c, i)))
  const matrix = new Array(json.nodes.length)
  const rotation = new Array(json.nodes.length)
  const used = new Set()
  const visit = (i) => {
    if (matrix[i]) return
    const n = json.nodes[i]
    const p = parent.get(i)
    if (p !== undefined) visit(p)
    const parentRotation = p === undefined ? [0, 0, 0, 1] : rotation[p]
    let q = n.rotation ?? [0, 0, 0, 1]
    const turn = pose[n.name]
    if (turn) {
      // q ← P⁻¹ · D · P · q: the turn is given in the figure's frame, P is the parent's rotation.
      q = qmul(qmul(qmul(qinv(parentRotation), fromEuler(turn)), parentRotation), q)
      used.add(n.name)
    }
    const local = n.matrix ?? compose(n.translation ?? [0, 0, 0], q, n.scale ?? [1, 1, 1])
    matrix[i] = p === undefined ? local : mul(matrix[p], local)
    rotation[i] = qmul(parentRotation, q)
  }
  json.nodes.forEach((_, i) => visit(i))
  return { matrix, used }
}

/** Every mesh of a file, skinned into the pose: [{ name, materials, positions, normals, indices }]. */
function meshes(glb, pose) {
  const { json } = glb
  const { matrix, used } = worlds(json, pose)
  const out = []
  json.nodes.forEach((node, ni) => {
    if (node.mesh === undefined) return
    const mesh = json.meshes[node.mesh]
    let joints = null
    if (node.skin !== undefined) {
      const skin = json.skins[node.skin]
      const inverse = skin.inverseBindMatrices !== undefined ? accessor(glb, skin.inverseBindMatrices) : skin.joints.map(() => IDENTITY)
      joints = skin.joints.map((j, k) => mul(matrix[j], inverse[k]))
    }
    for (const prim of mesh.primitives) {
      if ((prim.mode ?? 4) !== 4 || prim.attributes.POSITION === undefined) continue
      const pos = accessor(glb, prim.attributes.POSITION)
      const nor = prim.attributes.NORMAL !== undefined ? accessor(glb, prim.attributes.NORMAL) : pos.map(() => [0, 1, 0])
      const positions = new Array(pos.length)
      const normals = new Array(pos.length)
      if (joints && prim.attributes.JOINTS_0 !== undefined) {
        const j0 = accessor(glb, prim.attributes.JOINTS_0)
        const w0 = accessor(glb, prim.attributes.WEIGHTS_0)
        for (let i = 0; i < pos.length; i++) {
          const p = [0, 0, 0]
          const n = [0, 0, 0]
          let total = 0
          for (let k = 0; k < 4; k++) {
            const w = w0[i][k]
            if (!(w > 0)) continue
            const m = joints[j0[i][k]]
            const a = point(m, pos[i])
            const b = direction(m, nor[i])
            for (let c = 0; c < 3; c++) { p[c] += a[c] * w; n[c] += b[c] * w }
            total += w
          }
          positions[i] = p.map((v) => v / (total || 1))
          normals[i] = n
        }
      } else {
        for (let i = 0; i < pos.length; i++) {
          positions[i] = point(matrix[ni], pos[i])
          normals[i] = direction(matrix[ni], nor[i])
        }
      }
      for (const n of normals) {
        const l = Math.hypot(n[0], n[1], n[2]) || 1
        n[0] /= l; n[1] /= l; n[2] /= l
      }
      const indices = prim.indices !== undefined ? accessor(glb, prim.indices).map((r) => r[0]) : pos.map((_, i) => i)
      out.push({ name: node.name ?? mesh.name ?? "", material: json.materials?.[prim.material]?.name ?? "", positions, normals, indices })
    }
  })
  return { meshes: out, used }
}

function bounds(positions) {
  const lo = [Infinity, Infinity, Infinity]
  const hi = [-Infinity, -Infinity, -Infinity]
  for (const p of positions) for (let c = 0; c < 3; c++) { lo[c] = Math.min(lo[c], p[c]); hi[c] = Math.max(hi[c], p[c]) }
  return { lo, hi }
}
const fmt = (v) => v.map((x) => x.toFixed(2)).join(", ")

// ─── inspect ──────────────────────────────────────────────────────────────────
if (args.inspect) {
  const glb = readGlb(args.inspect)
  for (const m of meshes(glb, {}).meshes) {
    const b = bounds(m.positions)
    console.log(`mesh "${m.name}"  material "${m.material}"  ${m.indices.length / 3} tris  [${fmt(b.lo)}] .. [${fmt(b.hi)}]`)
  }
  const bones = new Set(glb.json.skins?.flatMap((s) => s.joints.map((j) => glb.json.nodes[j].name)) ?? [])
  console.log(`${bones.size} bones: ${[...bones].join(" ")}`)
  process.exit(0)
}

// ─── build ────────────────────────────────────────────────────────────────────
if (!args.repo || !args.recipe || !args.out) {
  console.error("usage: node tools/dcl_figure.mjs --repo=<avatar-assets> --recipe=<recipe.json> --out=<figure.glb>")
  process.exit(1)
}
const recipe = JSON.parse(readFileSync(args.recipe, "utf8"))
const pose = recipe.pose ?? {}
const skip = (recipe.skip ?? ["mask", "eyes", "eyebrows", "mouth"]).map((s) => s.toLowerCase())
const hideBody = (recipe.hideBody ?? []).map((s) => s.toLowerCase())
const named = (m, words) => words.some((w) => m.name.toLowerCase().includes(w) || m.material.toLowerCase().includes(w))

const positions = []
const normals = []
const indices = []
const posed = new Set()
for (const [i, rel] of [recipe.body, ...(recipe.parts ?? [])].entries()) {
  const built = meshes(readGlb(join(args.repo, rel)), pose)
  built.used.forEach((b) => posed.add(b))
  for (const m of built.meshes) {
    const left = named(m, skip) || (i === 0 && named(m, hideBody))
    console.log(`${left ? "  skip" : "  keep"}  ${rel.split("/").pop()}  "${m.name}"  ${m.indices.length / 3} tris`)
    if (left) continue
    const base = positions.length
    positions.push(...m.positions)
    normals.push(...m.normals)
    for (const k of m.indices) indices.push(base + k)
  }
}
for (const bone of Object.keys(pose)) if (!posed.has(bone)) console.warn(`pose names a bone no file has: ${bone}`)

const b = bounds(positions)
const vertexBytes = positions.length * 12
const bin = Buffer.alloc(vertexBytes * 2 + indices.length * 4)
positions.forEach((p, i) => p.forEach((v, c) => bin.writeFloatLE(v, i * 12 + c * 4)))
normals.forEach((n, i) => n.forEach((v, c) => bin.writeFloatLE(v, vertexBytes + i * 12 + c * 4)))
indices.forEach((k, i) => bin.writeUInt32LE(k, vertexBytes * 2 + i * 4))
const json = {
  asset: { version: "2.0", generator: "tools/dcl_figure.mjs", copyright: "Decentraland avatar-assets, Copyright 2019 Metaverse Holdings Ltd., Apache-2.0; posed and merged" },
  scene: 0,
  scenes: [{ nodes: [0] }],
  nodes: [{ name: "Figure", mesh: 0 }],
  meshes: [{ name: "Figure", primitives: [{ attributes: { POSITION: 0, NORMAL: 1 }, indices: 2 }] }],
  buffers: [{ byteLength: bin.length }],
  bufferViews: [
    { buffer: 0, byteOffset: 0, byteLength: vertexBytes, target: 34962 },
    { buffer: 0, byteOffset: vertexBytes, byteLength: vertexBytes, target: 34962 },
    { buffer: 0, byteOffset: vertexBytes * 2, byteLength: indices.length * 4, target: 34963 },
  ],
  accessors: [
    { bufferView: 0, componentType: 5126, count: positions.length, type: "VEC3", min: b.lo, max: b.hi },
    { bufferView: 1, componentType: 5126, count: positions.length, type: "VEC3" },
    { bufferView: 2, componentType: 5125, count: indices.length, type: "SCALAR" },
  ],
}
let text = JSON.stringify(json)
text += " ".repeat((4 - (Buffer.byteLength(text) % 4)) % 4)
const jsonBuf = Buffer.from(text, "utf8")
const header = Buffer.alloc(20)
header.writeUInt32LE(0x46546c67, 0)
header.writeUInt32LE(2, 4)
header.writeUInt32LE(28 + jsonBuf.length + bin.length, 8)
header.writeUInt32LE(jsonBuf.length, 12)
header.writeUInt32LE(0x4e4f534a, 16)
const binHeader = Buffer.alloc(8)
binHeader.writeUInt32LE(bin.length, 0)
binHeader.writeUInt32LE(0x004e4942, 4)
writeFileSync(args.out, Buffer.concat([header, jsonBuf, binHeader, bin]))
console.log(`wrote ${args.out}: ${indices.length / 3} triangles, [${fmt(b.lo)}] .. [${fmt(b.hi)}]`)
