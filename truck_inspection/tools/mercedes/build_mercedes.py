#!/usr/bin/env python3
"""Builds the game copy of the user's "Mercedes Truck" model (3dexport, 6x4 tractor unit, 3 axles).

  python3 tools/mercedes/build_mercedes.py \
      "source_originals/mercedes_truck/Mercedes Truck.glb" assets/models/mercedes_actros

The original GLB is only read, never changed. The output (scene.gltf + scene.bin + textures/) keeps
the original vertices (positions, normals, UVs) and images; the grouping into nodes, a few material
values and the triangle count change so the game can use it on a phone (needs numpy, scipy and the
"meshoptimizer" Python package):

  * The original single node "Object #0" has a stray transform (translation -29/-10/1, scale 1.5)
    that is dropped: the vertices are already in metres, wheels on the ground (y = 0), +Z forward,
    +X left (driver's side, left-hand drive), +Y up - the game's truck frame.
  * Six wheel nodes, each with its origin on the wheel centre so the game can steer and spin it:
    WHEEL_LF / WHEEL_RF (front axle), WHEEL_LR / WHEEL_RR (1st rear axle), WHEEL_LR2 / WHEEL_RR2
    (2nd rear axle; twin tyres grouped). Every connected piece (tyre, rim, nuts, hub cap) whose
    vertices all lie inside a wheel's cylinder goes to that wheel.
  * The cab's inside (material 14-inside, 9 pieces): MB_cabina (shell: walls, roof, floor, rear
    panels) stays; the dashboard (MB_salpicadero), steering wheel + column (MB_volante) and the
    seats + headrests (MB_asientos) get own nodes, which the game hides: it puts the Scania cab's
    dashboard, live instruments, steering wheel and seats there instead.
  * Body_<nn>_<material>: everything else, one node per original primitive; the pieces that lie
    wholly behind the cab (chassis, fifth wheel, tanks, rear wings and lamps: 2/3 of the triangles)
    go to Body_<nn>_<material>_rear, which the game hides while the camera is in the cab (nothing
    behind the cab's back wall can be seen from the driver's seat).
  * Triangles: the original has 534 644 (about 2.6 times the Scania model). Every primitive over
    SIMPLIFY_MIN triangles is simplified with meshoptimizer (edge collapses onto the original
    vertices, so normals and UVs are the original ones) up to SIMPLIFY_ERROR metres of surface
    deviation: 2 mm (tyre tread 6 mm), below a pixel in the game's views. Godot then makes its own
    LODs from that.
    The tyres are flat-shaded in the original (every triangle its own 3 vertices, which blocks any
    simplification): their vertices are welded by position first, with the averaged normal (the
    rubber is near black and has no texture), then simplified the same way.
  * One primitive per material in each node (a wheel had 27 pieces of the same chrome): fewer draws.
  * Shadow proxies (material "shadow_proxy", drawn only into the shadow map by the game): the
    shadow does not need the bolts and tread, so SHADOW_body / SHADOW_body_rear (every opaque body
    part, cab shell included) and a <wheel>_shadow child per wheel are the same parts welded and
    simplified to SHADOW_ERROR. The visible parts then cast no shadow of their own.
  * Materials (the original look kept, values fixed for a real-time renderer):
      - glass (Glass_Thin_Clear, 14-glass_black) is opaque black in the original (its transparency
        was lost on export): made transparent, so the road is seen from the cab;
      - chrome (Chrome_Fingerprints) has metallic 0 / roughness 0.86 (matt grey): made metallic;
      - the mirror glass (14-mirror) is black: made a bright metal;
      - the tyre material PVC_Black_Matte_001 is named "tire" (the game finds tyres by this name).
"""
import json
import os
import struct
import sys

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

SRC, OUT = sys.argv[1], sys.argv[2]

# wheel cylinders measured on the tyres (metres): axle z centres, radius, and the x band per side
AXLES = {"F": 1.85, "R1": -1.61, "R2": -2.95}
WHEEL_Y = 0.54
WHEEL_R = 0.56  # a little more than the tyre radius (0.54): rims, nuts and caps are inside
X_BAND = (0.55, 1.32)
WHEEL_NAMES = {("F", True): "WHEEL_LF", ("F", False): "WHEEL_RF",
               ("R1", True): "WHEEL_LR", ("R1", False): "WHEEL_RR",
               ("R2", True): "WHEEL_LR2", ("R2", False): "WHEEL_RR2"}
INSIDE_MAT = "14-inside"
REAR_Z = 1.1  # pieces whose every vertex is behind this z (the cab's back wall is at 1.21) are "_rear"
SIMPLIFY_MIN = 1500  # triangles
SIMPLIFY_ERROR = 0.002  # metres (absolute surface deviation)
TYRE_ERROR = 0.006  # the tread (near-black rubber): under a pixel from 4 m in the game's views
SHADOW_ERROR = 0.015  # shadow proxies: 1.5 cm, under a shadow-map texel


def weld(ind, pos, nrm, uv):
    """Welds vertices at the same position (0.05 mm) into one, with the mean normal."""
    _, first, inv = np.unique(np.round(pos * 20000).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    n = np.zeros((len(first), 3))
    np.add.at(n, inv, nrm)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    return inv[ind], pos[first], n, uv[first]


def simplify(ind, pos, nrm, error=SIMPLIFY_ERROR, nrm_weight=0.5):
    """meshoptimizer's simplifyWithAttributes (index buffer only: the vertices stay the original
    ones), absolute error SIMPLIFY_ERROR, normals weighted so creases and smooth panels keep their
    shading. Returns the new triangle index array."""
    import ctypes
    from meshoptimizer._loader import lib
    f = lib.meshopt_simplifyWithAttributes
    vp = ctypes.c_void_p
    f.argtypes = [vp, vp, ctypes.c_size_t, vp, ctypes.c_size_t, ctypes.c_size_t, vp, ctypes.c_size_t, vp,
                  ctypes.c_size_t, vp, ctypes.c_size_t, ctypes.c_float, ctypes.c_uint, vp]
    f.restype = ctypes.c_size_t
    ind = np.ascontiguousarray(ind.reshape(-1), np.uint32)
    pos = np.ascontiguousarray(pos, np.float32)
    nrm = np.ascontiguousarray(nrm, np.float32)
    dst = np.zeros_like(ind)
    wts = np.array([nrm_weight] * 3, np.float32)
    err = ctypes.c_float(0.0)
    n = f(dst.ctypes.data, ind.ctypes.data, len(ind), pos.ctypes.data, len(pos), 12, nrm.ctypes.data, 12,
          wts.ctypes.data, 3, None, 0, error, 1 << 2, ctypes.addressof(err))  # 1<<2: absolute error
    return dst[:n].reshape(-1, 3).astype(np.int64)


def load_glb(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF"
    off, js, bn = 12, None, None
    while off < len(data):
        ln, typ = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + ln]
        if typ == 0x4E4F534A:
            js = json.loads(chunk)
        elif typ == 0x004E4942:
            bn = chunk
        off += 8 + ln
    return js, bn


g, b = load_glb(SRC)
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def accessor(i):
    a = g["accessors"][i]
    bv = g["bufferViews"][a["bufferView"]]
    dt = np.dtype(CT[a["componentType"]])
    n = NC[a["type"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride", dt.itemsize * n)
    raw = np.frombuffer(b, dtype=np.uint8, count=stride * (a["count"] - 1) + dt.itemsize * n, offset=start)
    out = np.lib.stride_tricks.as_strided(raw, shape=(a["count"], dt.itemsize * n), strides=(stride, 1)).copy()
    return out.view(dt).reshape(a["count"], n)


assert len(g["meshes"]) == 1 and len(g["nodes"]) == 1, "expected the single-node original"


class Prim:
    pass


prims = []
for pi, p in enumerate(g["meshes"][0]["primitives"]):
    assert p.get("mode", 4) == 4
    pr = Prim()
    pr.i = pi
    pr.mat = p["material"]
    pr.pos = accessor(p["attributes"]["POSITION"]).astype(np.float64)
    pr.nrm = accessor(p["attributes"]["NORMAL"]).astype(np.float64)
    pr.uv = accessor(p["attributes"]["TEXCOORD_0"]).astype(np.float64)
    pr.idx = accessor(p["indices"]).reshape(-1, 3).astype(np.int64)
    # connected pieces (vertices welded by position: the pieces have split normals / UV seams)
    q = np.round(pr.pos * 2000).astype(np.int64)
    _, inv = np.unique(q, axis=0, return_inverse=True)
    inv = inv.ravel()
    fw = inv[pr.idx]
    n = int(inv.max()) + 1
    r = np.concatenate([fw[:, 0], fw[:, 1], fw[:, 2]])
    c = np.concatenate([fw[:, 1], fw[:, 2], fw[:, 0]])
    _, lab = connected_components(coo_matrix((np.ones(len(r)), (r, c)), shape=(n, n)), directed=False)
    pr.comp = lab[fw[:, 0]]  # per triangle
    prims.append(pr)


def mat_name(pr):
    return g["materials"][pr.mat]["name"]


# ---------------------------------------------------------------- grouping
groups = {}  # node name -> [(prim, triangle mask)]


def add(name, pr, mask):
    if mask.any():
        groups.setdefault(name, []).append((pr, mask))


def wheel_of(v):
    """The wheel whose cylinder holds all vertices v, or None."""
    for ax, zc in AXLES.items():
        d = np.hypot(v[:, 1] - WHEEL_Y, v[:, 2] - zc)
        if d.max() > WHEEL_R:
            continue
        for left in (True, False):
            x = v[:, 0] if left else -v[:, 0]
            if x.min() >= X_BAND[0] and x.max() <= X_BAND[1]:
                return WHEEL_NAMES[(ax, left)]
    return None


def inside_part(lo, hi, ntri):
    """Name of a piece of the cab's inside (14-inside), from the inspection of the 9 pieces."""
    if ntri == 2864:
        return "MB_volante"  # steering wheel + column
    if ntri == 2300:
        return "MB_salpicadero"  # dashboard
    if ntri in (1216, 496):
        return "MB_asientos"  # seats, headrests
    return "MB_cabina"  # shell (2576) + the two rear panels (168)


for pr in prims:
    name = mat_name(pr)
    body = np.ones(len(pr.idx), bool)
    for ci in np.unique(pr.comp):
        m = pr.comp == ci
        v = pr.pos[np.unique(pr.idx[m])]
        if name == INSIDE_MAT:
            add(inside_part(v.min(0), v.max(0), int(m.sum())), pr, m)
            body &= ~m
            continue
        w = wheel_of(v)
        if w:
            add(w, pr, m)
            body &= ~m
    safe = "".join(ch if ch.isalnum() else "_" for ch in name.split(" #")[0]).strip("_")
    rear = np.zeros(len(pr.idx), bool)
    for ci in np.unique(pr.comp[body]):
        m = body & (pr.comp == ci)
        if pr.pos[np.unique(pr.idx[m])][:, 2].max() < REAR_Z:
            rear |= m
    add("Body_%02d_%s" % (pr.i, safe), pr, body & ~rear)
    add("Body_%02d_%s_rear" % (pr.i, safe), pr, rear)

# wheel pivots: y/z from the tyre pieces (axle centre), x the middle of the wheel's pieces
pivots, radius = {}, {}
tyre_mat = next(i for i, m in enumerate(g["materials"]) if m["name"].startswith("PVC_Black_Matte_001"))
for wname in WHEEL_NAMES.values():
    assert wname in groups, "wheel %s found no pieces" % wname
    allv = np.concatenate([pr.pos[np.unique(pr.idx[m])] for pr, m in groups[wname]])
    tyres = [pr.pos[np.unique(pr.idx[m])] for pr, m in groups[wname] if pr.mat == tyre_mat]
    assert tyres, "wheel %s has no tyre" % wname
    tv = np.concatenate(tyres)
    lo, hi = tv.min(0), tv.max(0)
    piv = np.eye(4)
    piv[:3, 3] = [(allv[:, 0].min() + allv[:, 0].max()) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2]
    pivots[wname] = piv
    radius[wname] = (hi[1] - lo[1]) / 2

# ---------------------------------------------------------------- materials
materials = json.loads(json.dumps(g["materials"]))
for m in materials:
    n = m["name"]
    pbr = m.setdefault("pbrMetallicRoughness", {})
    if n.startswith("PVC_Black_Matte_001"):
        m["name"] = "tire"
    elif n.startswith("Glass_Thin_Clear"):
        m["alphaMode"] = "BLEND"
        pbr.update({"baseColorFactor": [0.03, 0.035, 0.04, 0.22], "metallicFactor": 0.0, "roughnessFactor": 0.05})
    elif n == "14-glass_black":
        m["alphaMode"] = "BLEND"
        pbr.update({"baseColorFactor": [0.02, 0.022, 0.025, 0.3], "metallicFactor": 0.0, "roughnessFactor": 0.1})
    elif n.startswith("Chrome_"):
        pbr.update({"baseColorFactor": [0.8, 0.8, 0.8, 1.0], "metallicFactor": 1.0, "roughnessFactor": 0.22})
    elif n == "14-mirror":
        pbr.update({"baseColorFactor": [0.85, 0.87, 0.9, 1.0], "metallicFactor": 1.0, "roughnessFactor": 0.05})
    m.get("extensions", {}).pop("KHR_materials_specular", None)
    if not m.get("extensions"):
        m.pop("extensions", None)

# ---------------------------------------------------------------- write glTF
binbuf = bytearray()
views, accs = [], []


def blob(arr, target, comp, typ, minmax=False):
    while len(binbuf) % 4:
        binbuf.append(0)
    raw = arr.tobytes()
    views.append({"buffer": 0, "byteOffset": len(binbuf), "byteLength": len(raw), "target": target})
    binbuf.extend(raw)
    a = {"bufferView": len(views) - 1, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
    if minmax:
        a["min"] = [float(x) for x in arr.min(0)]
        a["max"] = [float(x) for x in arr.max(0)]
    accs.append(a)
    return len(accs) - 1


meshes, nodes, children = [], [], []
report = {}
blend_mats = {i for i, m in enumerate(materials) if m.get("alphaMode") == "BLEND"}
materials.append({"name": "shadow_proxy", "pbrMetallicRoughness": {"baseColorFactor": [0.2, 0.2, 0.2, 1.0],
                                                                    "metallicFactor": 0.0, "roughnessFactor": 1.0}})
SHADOW_MAT = len(materials) - 1


def shadow_mesh(name, parts, piv):
    """One welded, simplified primitive of every opaque triangle of `parts` (positions only)."""
    P, I, base = [], [], 0
    for pr, m in parts:
        if pr.mat in blend_mats:
            continue
        idx = pr.idx[m]
        used, remap = np.unique(idx, return_inverse=True)
        P.append(pr.pos[used]), I.append(remap.reshape(-1, 3) + base)
        base += len(used)
    pos, ind = np.concatenate(P), np.concatenate(I)
    ind, pos, nrm, _ = weld(ind, pos, np.zeros_like(pos) + [0, 1, 0], np.zeros((len(pos), 2)))
    ind = simplify(ind, pos, nrm, SHADOW_ERROR, 0.0)
    used, remap = np.unique(ind, return_inverse=True)
    meshes.append({"name": name, "primitives": [{
        "attributes": {"POSITION": blob((pos[used] - piv[:3, 3]).astype(np.float32), 34962, 5126, "VEC3", True),
                       "NORMAL": blob(nrm[used].astype(np.float32), 34962, 5126, "VEC3")},
        "indices": blob(remap.reshape(-1).astype(np.uint32), 34963, 5125, "SCALAR"),
        "material": SHADOW_MAT, "mode": 4}]})
    nodes.append({"name": name, "mesh": len(meshes) - 1})
    report[name] = (0, len(ind))
    return len(nodes) - 1


for rear in (False, True):
    parts = [pm for n in groups if (n.startswith("Body_") or n == "MB_cabina") and n.endswith("_rear") == rear
             for pm in groups[n]]
    children.append(shadow_mesh("SHADOW_body" + ("_rear" if rear else ""), parts, np.eye(4)))
wheel_shadow = {w: shadow_mesh(w + "_shadow", groups[w], pivots[w]) for w in WHEEL_NAMES.values()}
for name in sorted(groups):
    piv = pivots.get(name, np.eye(4))
    prs, tris, tris0 = [], 0, 0
    by_mat = {}
    for pr, m in groups[name]:
        by_mat.setdefault(pr.mat, []).append((pr, m))
    for mat_i, parts in by_mat.items():
        P, N, U, I = [], [], [], []
        base = 0
        for pr, m in parts:
            idx = pr.idx[m]
            tris0 += len(idx)
            used, remap = np.unique(idx, return_inverse=True)
            ind, pos, nrm, uv = remap.reshape(-1, 3), pr.pos[used], pr.nrm[used], pr.uv[used]
            if pr.mat == tyre_mat:
                ind, pos, nrm, uv = weld(ind, pos, nrm, uv)
            P.append(pos), N.append(nrm), U.append(uv), I.append(ind + base)
            base += len(pos)
        pos, nrm, uv, ind = np.concatenate(P), np.concatenate(N), np.concatenate(U), np.concatenate(I)
        if len(ind) > SIMPLIFY_MIN:
            ind = simplify(ind, pos, nrm, TYRE_ERROR if mat_i == tyre_mat else SIMPLIFY_ERROR)
        used, remap = np.unique(ind, return_inverse=True)
        prs.append({"attributes": {"POSITION": blob((pos[used] - piv[:3, 3]).astype(np.float32), 34962, 5126, "VEC3", True),
                                   "NORMAL": blob(nrm[used].astype(np.float32), 34962, 5126, "VEC3"),
                                   "TEXCOORD_0": blob(uv[used].astype(np.float32), 34962, 5126, "VEC2")},
                    "indices": blob(remap.reshape(-1).astype(np.uint32), 34963, 5125, "SCALAR"),
                    "material": mat_i, "mode": 4})
        tris += len(ind)
    meshes.append({"name": name, "primitives": prs})
    nd = {"name": name, "mesh": len(meshes) - 1}
    if name in pivots:
        nd["translation"] = [float(v) for v in piv[:3, 3]]
    if name in wheel_shadow:
        nd["children"] = [wheel_shadow[name]]
    nodes.append(nd)
    children.append(len(nodes) - 1)
    report[name] = (tris0, tris)
nodes.append({"name": "MercedesActros", "children": children})

os.makedirs(os.path.join(OUT, "textures"), exist_ok=True)
images = []
for i, im in enumerate(g["images"]):
    bv = g["bufferViews"][im["bufferView"]]
    data = b[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]]
    fn = "textures/%s.%s" % (im.get("name", "img%d" % i), "jpg" if im["mimeType"] == "image/jpeg" else "png")
    open(os.path.join(OUT, fn), "wb").write(data)  # byte-identical
    images.append({"uri": fn, "name": os.path.basename(fn)})

out = {
    "asset": {"version": "2.0", "generator": "truck_inspection/tools/mercedes/build_mercedes.py",
              "extras": {"derived": "Made for the game from the unmodified original "
                                    "(source_originals/mercedes_truck/Mercedes Truck.glb): original vertices, "
                                    "normals, UVs and images; triangles simplified (meshoptimizer, 2 mm); "
                                    "stray node transform dropped; 6 wheel nodes; parts behind the cab in "
                                    "*_rear nodes; cab inside split; glass transparent, chrome metallic."}},
    "scene": 0, "scenes": [{"name": "MercedesActros", "nodes": [len(nodes) - 1]}],
    "nodes": nodes, "meshes": meshes, "materials": materials,
    "textures": g["textures"], "samplers": g.get("samplers", []), "images": images,
    "accessors": accs, "bufferViews": views,
    "buffers": [{"uri": "scene.bin", "byteLength": len(binbuf)}],
}
open(os.path.join(OUT, "scene.bin"), "wb").write(bytes(binbuf))
json.dump(out, open(os.path.join(OUT, "scene.gltf"), "w"), indent=1)
total = sum(len(p.idx) for p in prims)
assert sum(r[0] for r in report.values()) == total, (sum(r[0] for r in report.values()), total)
vis = {k: r for k, r in report.items() if "SHADOW" not in k and not k.endswith("_shadow")}
print("triangles: %d drawn (original %d), behind the cab (_rear): %d; shadow proxies %d" % (
      sum(r[1] for r in vis.values()), total, sum(r[1] for k, r in vis.items() if k.endswith("_rear")),
      sum(r[1] for k, r in report.items() if k not in vis)))
for k in sorted(report):
    print("  %-40s %7d -> %7d" % (k, report[k][0], report[k][1]))
for k in sorted(pivots):
    print("%-10s centre %s  tyre radius %.3f m" % (k, np.round(pivots[k][:3, 3], 3), radius[k]))
