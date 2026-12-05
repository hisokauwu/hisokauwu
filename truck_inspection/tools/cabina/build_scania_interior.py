#!/usr/bin/env python3
"""Builds the game copy of "Scania Truck+Interior" (jsa201077, Sketchfab, CC BY 4.0).

  python3 tools/cabina/build_scania_interior.py \
      source_originals/scania_truckinterior/scania_truckinterior.glb assets/models/scania_interior \
      [source_originals/scania_cabin_textures_v2]

The original GLB is only read, never changed. The output (scene.gltf + scene.bin + textures/) holds
the SAME triangles, normals, UVs, materials and images; only the grouping into nodes changes so the
game can use it (needs numpy):

  * WHEEL_LF / WHEEL_RF / WHEEL_LR / WHEEL_RR: the original wheel meshes are mixed (one node held
    wheels of both axles); every connected piece of the wheel material is given to its wheel, and
    each wheel node has its origin on the wheel centre so the game can steer and spin it.
  * VolanteCabina (steering wheel; a name ending in "_Wheel" would make Godot import a VehicleWheel3D): rim, spokes, hub and buttons (original nodes 14 + the rotating part of 38),
    origin on the wheel centre, local +Z along the column (away from the driver) - the game turns
    it about +Z. SteeringColumn: column and stalks (static).
  * INT_<part>: the 11 interior parts of the phase-1 inspection (docs/cabina_scania_interior),
    split out of the cab liner; each has its own material with the ORIGINAL atlas texture and the
    ORIGINAL UVs (non-metallic: the original New_Material01 is metallic 1.0 + clearcoat, which makes
    an interior look like dark chrome). INT_techo / INT_suelo (headliner, floor): their UVs are
    collapsed to one point in the original, so they get a plain colour.
  * Steering wheel and column: material INT_volante = the original 0___Default texture, but
    non-metallic (the original is metallic 1.0: a dark chrome wheel).
  * CabLight: marker in the middle of the cab, under the headliner (the game's cab fill light).
  * DriverEye: marker at the driver's eye, worked out from the seat (sitting surface + 0.80 m sitting
    eye height, on the steering column, 0.17 m in front of the backrest): the game's cabin camera.
  * Steering wheel: pivot on the rim centre (circle fit), wheel and column tilted 7 degrees down.
  * With the V2 texture folder (3rd argument): PANEL_cuadro / PANEL_gps / PANEL_mandos, thin panels
    on the dashboard band with own 0..1 UVs, and the V2 images copied to textures_v2/ (put on by
    the game). Needs Pillow (to find the screen baked into the atlas).
  * Every other part: Exterior_<original node>, original material.
Positions are baked into the model space of the original scene (front +Z, driver side +X, up +Y;
1 unit ~ 0.074 m: the game scales by the tyre radius).
"""
import json
import os
import struct
import sys

import numpy as np

SRC, OUT = sys.argv[1], sys.argv[2]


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
    return out.view(dt).reshape(a["count"], n).astype(np.float64 if dt == np.float32 else np.int64)


def local(n):
    if "matrix" in n:
        return np.array(n["matrix"], dtype=np.float64).reshape(4, 4).T
    M = np.eye(4)
    if "scale" in n:
        M = np.diag(list(n["scale"]) + [1.0]) @ M
    if "rotation" in n:
        x, y, z, w = n["rotation"]
        R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                      [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                      [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        M4 = np.eye(4); M4[:3, :3] = R; M = M4 @ M
    if "translation" in n:
        T = np.eye(4); T[:3, 3] = n["translation"]; M = T @ M
    return M


W = {}


def walk(i, P):
    W[i] = P @ local(g["nodes"][i])
    for c in g["nodes"][i].get("children", []):
        walk(c, W[i])


for r in g["scenes"][g.get("scene", 0)]["nodes"]:
    walk(r, np.eye(4))

MAT = {m["name"]: i for i, m in enumerate(g["materials"])}


class Prim:
    def __init__(self, node, p):
        M = W[node]
        self.node = node
        self.mat = p["material"]
        pos = accessor(p["attributes"]["POSITION"])
        self.pos = pos @ M[:3, :3].T + M[:3, 3]
        nrm = accessor(p["attributes"]["NORMAL"]) @ np.linalg.inv(M[:3, :3])
        self.nrm = nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-12)
        self.uv = accessor(p["attributes"]["TEXCOORD_0"])
        self.idx = accessor(p["indices"]).reshape(-1, 3)

    def components(self):
        """Connected pieces (vertices welded by position, 1e-3): label per triangle."""
        key = np.round(self.pos, 3)
        _, inv = np.unique(key, axis=0, return_inverse=True)
        inv = inv.ravel()
        par = np.arange(inv.max() + 1)

        def f(x):
            while par[x] != x:
                par[x] = par[par[x]]
                x = par[x]
            return x
        for t in self.idx:
            a, b_, c = f(inv[t[0]]), f(inv[t[1]]), f(inv[t[2]])
            par[b_] = a
            par[f(c)] = a
        return np.array([f(inv[t[0]]) for t in self.idx])


prims = []
for i, n in enumerate(g["nodes"]):
    if "mesh" in n:
        for p in g["meshes"][n["mesh"]]["primitives"]:
            prims.append(Prim(i, p))

# ---------------------------------------------------------------- grouping
groups = {}  # node name -> list of (material, Prim, triangle mask)
pivots = {}  # node name -> 4x4 (node transform; vertices are stored relative to it)


def add(name, mat, pr, mask):
    """Triangles `mask` of `pr` go to node `name` with material `mat` (one surface per material
    and source primitive: masks of the same pair are merged)."""
    if not mask.sum():
        return
    lst = groups.setdefault(name, [])
    for k, (m0, p0, mk) in enumerate(lst):
        if m0 == mat and p0 is pr:
            lst[k] = (m0, p0, mk | mask)
            return
    lst.append((mat, pr, mask))


def liner_region(c):
    x, y, z = c
    if z > 29 and 4.4 < x < 13.2 and y > 27.5:
        return "cuadro_instrumentos"
    if z > 29 and abs(x) < 13.2 and y < 31.6:
        return "salpicadero"
    if z > 29 and abs(x) >= 13.2:
        return "pilares_a_marco_parabrisas"
    if x > 12.3 and 21 < z <= 29:
        return "puerta_conductor"
    if x < -12.3 and 21 < z <= 29:
        return "puerta_acompanante"
    if z <= 21:
        return "pared_trasera"
    return "paneles_interiores_otros"


# triangle counts of the phase-1 inspection: the pieces are found again exactly
COMP36 = {
    "liner": (1711, 842),
    "asiento_conductor": ([(3192, 124), (2412, 18), (2486, 20), (2535, 8), (2559, 30)]),
    "asiento_acompanante": ([(1092, 124), (809, 18), (907, 20), (1024, 8), (1064, 12), (1792, 18)]),
    "consola_central": ([(2492, 20)]),
    "litera_y_estante": ([(2467, 24), (621, 12)]),
}
PLASTIC = {"metallic": 0.0, "rough": 0.72}
FABRIC = {"metallic": 0.0, "rough": 0.95}
INT_KIND = {"salpicadero": PLASTIC, "cuadro_instrumentos": PLASTIC, "consola_central": PLASTIC,
            "puerta_conductor": PLASTIC, "puerta_acompanante": PLASTIC,
            "pilares_a_marco_parabrisas": PLASTIC, "pared_trasera": FABRIC,
            "paneles_interiores_otros": PLASTIC, "asiento_conductor": FABRIC,
            "asiento_acompanante": FABRIC, "litera_y_estante": FABRIC}
new_mats = {}  # name -> material dict (appended to the original list)


def int_mat(region):
    name = "INT_" + region
    if name not in new_mats:
        base = g["materials"][MAT["New_Material01"]]
        k = INT_KIND[region]
        new_mats[name] = {"name": name, "doubleSided": True, "pbrMetallicRoughness": {
            "baseColorTexture": dict(base["pbrMetallicRoughness"]["baseColorTexture"]),
            "metallicFactor": k["metallic"], "roughnessFactor": k["rough"]}}
    return name


new_mats["INT_volante"] = {"name": "INT_volante", "doubleSided": True, "pbrMetallicRoughness": {
    "baseColorTexture": dict(g["materials"][MAT["0___Default"]]["pbrMetallicRoughness"]["baseColorTexture"]),
    "metallicFactor": 0.0, "roughnessFactor": 0.55}}
new_mats["INT_techo"] = {"name": "INT_techo", "doubleSided": True, "pbrMetallicRoughness": {
    "baseColorFactor": [0.42, 0.41, 0.39, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.9}}
new_mats["INT_suelo"] = {"name": "INT_suelo", "doubleSided": True, "pbrMetallicRoughness": {
    "baseColorFactor": [0.05, 0.05, 0.05, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.95}}

wheel_name = {("F", True): "WHEEL_LF", ("F", False): "WHEEL_RF", ("R", True): "WHEEL_LR", ("R", False): "WHEEL_RR"}
seat = {}
sw_rot = []   # (Prim, mask) rotating with the steering wheel
sw_static = []
for pr in prims:
    mname = g["materials"][pr.mat]["name"]
    tri = pr.pos[pr.idx]
    cen = tri.mean(1)
    if mname == "2___Default":  # wheels
        lab = pr.components()
        for L in np.unique(lab):
            m = lab == L
            v = tri[m].reshape(-1, 3)
            lo, hi = v.min(0), v.max(0)
            ax = "F" if lo[2] > 12 and hi[2] < 29 else "R" if lo[2] > -38 and hi[2] < -20 else None
            assert ax and (lo[0] > 0 or hi[0] < 0), (pr.node, lo, hi)
            add(wheel_name[(ax, bool(lo[0] > 0))], pr.mat, pr, m)
        continue
    if pr.node == 36:
        lab = pr.components()
        used = np.zeros(len(lab), bool)
        L, cnt = COMP36["liner"]
        m = lab == L
        assert m.sum() == cnt, ("liner", m.sum())
        regs = np.array([liner_region(c) for c in cen])
        for r in INT_KIND:
            add("INT_" + r, int_mat(r), pr, m & (regs == r))
        used |= m
        for r in ("asiento_conductor", "asiento_acompanante", "consola_central", "litera_y_estante"):
            for L, cnt in COMP36[r]:
                m = lab == L
                assert m.sum() == cnt, (r, L, m.sum())
                add("INT_" + r, int_mat(r), pr, m)
                used |= m
                seat[(r, L)] = tri[m].reshape(-1, 3)
        add("Exterior_36", pr.mat, pr, ~used)
        continue
    if pr.node == 30:
        lab = pr.components()
        mt, mf = lab == 2668, lab == 1624
        assert mt.sum() == 41 and mf.sum() == 14, (mt.sum(), mf.sum())
        add("INT_techo", "INT_techo", pr, mt)
        add("INT_suelo", "INT_suelo", pr, mf)
        add("Exterior_30", pr.mat, pr, ~(mt | mf))
        continue
    if pr.node == 14:
        sw_rot.append((pr, np.ones(len(pr.idx), bool)))
        continue
    if pr.node == 38:
        sw_static.append(pr)
        continue
    add("Exterior_%d" % pr.node, pr.mat, pr, np.ones(len(pr.idx), bool))

# steering wheel frame from the rim: plane by PCA, normal towards the driver (-Z), X horizontal.
# Centre: circle fitted to the OUTER rim (the vertex mean is pulled ~5 cm down by the dense hub).
rim = np.vstack([pr.pos[pr.idx[m]].reshape(-1, 3) for pr, m in sw_rot])
_, _, Vt = np.linalg.svd(rim - rim.mean(0), full_matrices=False)
nrm = Vt[2] if Vt[2][2] < 0 else -Vt[2]          # towards the driver
Z = -nrm                                          # local +Z: along the column, away from the driver
X = np.array([1.0, 0.0, 0.0]) - Z * Z[0]; X /= np.linalg.norm(X)   # horizontal, towards +X
Y = np.cross(Z, X)
c = rim.mean(0)
turn_masks = []
for pr in sw_static:  # node 38: rim/hub covers turn, column and stalks (well behind the rim) do not
    lab = pr.components()
    turn = np.zeros(len(lab), bool)
    for L in np.unique(lab):
        m = lab == L
        axial = (pr.pos[pr.idx[m]].reshape(-1, 3) - c) @ nrm
        if axial.min() > -1.4:
            turn |= m
    turn_masks.append((pr, turn))
    add("VolanteCabina", "INT_volante", pr, turn)
    add("SteeringColumn", "INT_volante", pr, ~turn)
for pr, m in sw_rot:
    add("VolanteCabina", "INT_volante", pr, m)
# everything that turns (node 14 = upper rim + hub, node 38 = lower rim and covers)
allv = np.vstack([pr.pos[pr.idx[m]].reshape(-1, 3) for pr, m in sw_rot + turn_masks])
def fit_rim(X, Y, c0):
    """Circle through the outermost vertex of each 15-degree sector (in-plane coordinates)."""
    q2 = np.c_[(allv - c0) @ X, (allv - c0) @ Y]
    c2 = (q2.min(0) + q2.max(0)) / 2              # start: middle of the in-plane extent
    for _ in range(10):
        d = q2 - c2
        ang = ((np.arctan2(d[:, 1], d[:, 0]) + np.pi) / (2 * np.pi) * 24).astype(int) % 24
        rr = np.hypot(d[:, 0], d[:, 1])
        sel = np.array([np.nonzero(ang == k)[0][np.argmax(rr[ang == k])] for k in range(24) if (ang == k).any()])
        pts = q2[sel]
        A = np.c_[2 * pts, np.ones(len(pts))]
        sol = np.linalg.lstsq(A, (pts ** 2).sum(1), rcond=None)[0]
        c2 = sol[:2]
    r = np.sqrt(sol[2] + c2 @ c2)
    return c0 + c2[0] * X + c2[1] * Y, r, np.abs(np.hypot(*(pts - c2).T) - r).max(), len(pts), allv[sel]


for _ in range(2):   # second pass: plane of the outer rim itself (the hub is not in that plane)
    c_fit, rim_r, rim_res, nsect, outer = fit_rim(X, Y, c)
    _, _, Vt = np.linalg.svd(outer - outer.mean(0), full_matrices=False)
    nrm = Vt[2] if Vt[2][2] < 0 else -Vt[2]
    Z = -nrm
    X = np.array([1.0, 0.0, 0.0]) - Z * Z[0]; X /= np.linalg.norm(X)
    Y = np.cross(Z, X)
    c = c_fit + Z * ((outer - c_fit) @ Z).mean()
R = np.stack([X, Y, Z], 1)
c_fit, rim_r, rim_res, nsect, outer = fit_rim(X, Y, c)
assert nsect == 24 and rim_res < 0.01 / 0.0746, ("rim fit", nsect, rim_res)
c = c_fit + Z * ((outer - c_fit) @ Z).mean()      # rim centre, in the rim's mid-plane
# Column tilt (visual only; real truck columns tilt): in the model the dashboard band sits low behind
# a high wheel, so from the driver's eye the new instrument cluster (PANEL_cuadro) is mostly hidden
# by the hub. The wheel and column are tilted COLUMN_TILT_DEG down about a horizontal axis through
# the column, COLUMN_TILT_PIVOT behind the rim centre (the wheel drops ~3 cm): the whole cluster
# is then seen between the hub and the rim.
COLUMN_TILT_DEG = 7.0
COLUMN_TILT_PIVOT = 0.30   # m along the column
piv_pt = c + Z * (COLUMN_TILT_PIVOT / 0.0746)


def _rot(axis, a):
    axis = axis / np.linalg.norm(axis)
    K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K


Rt = _rot(X, np.radians(COLUMN_TILT_DEG))
if (Rt @ (c - piv_pt))[1] > (c - piv_pt)[1]:      # the sign that lowers the wheel
    Rt = _rot(X, -np.radians(COLUMN_TILT_DEG))
c_untilted = c.copy()
for pr in [p_ for p_, _ in sw_rot] + sw_static:  # nodes 14 and 38 hold only wheel and column
    pr.pos = (pr.pos - piv_pt) @ Rt.T + piv_pt
    pr.nrm = pr.nrm @ Rt.T
c = piv_pt + Rt @ (c - piv_pt)
Z = Rt @ Z; Y = Rt @ Y; X = Rt @ X
R = np.stack([X, Y, Z], 1)                        # the node frame follows the tilted column
P = np.eye(4); P[:3, :3] = R; P[:3, 3] = c
pivots["VolanteCabina"] = P

# wheel pivots: centre of each wheel (y/z: tyre centre; x: middle of the wheel's pieces)
radius = {}
for wn in wheel_name.values():
    v = np.vstack([pr.pos[pr.idx[m]].reshape(-1, 3) for _, pr, m in groups[wn]])
    lo, hi = v.min(0), v.max(0)
    P = np.eye(4); P[:3, 3] = (lo + hi) / 2
    pivots[wn] = P
    radius[wn] = (hi[1] - lo[1]) / 2
scale = 0.52 / radius["WHEEL_LF"]  # what the game does (cfg.wheel_radius / front tyre radius)

# driver's eye. Height: the sitting surface of the cushion (ray down the seat centreline, middle of
# the cushion) + EYE_ABOVE_SEAT (sitting eye height of an average adult, ~0.80 m; the 2-3 cm the
# cushion sinks are about what a driver raises the air seat to see the instruments). Across: on the
# steering column (the driver faces the wheel).
# Fore/aft: 0.17 m in front of the backrest at eye height.
EYE_ABOVE_SEAT = 0.80


def ray_hits(T, o, d):
    """Distances along d (sorted) of ray o + t d hitting triangles T[n,3,3], and the triangle ids."""
    e1 = T[:, 1] - T[:, 0]; e2 = T[:, 2] - T[:, 0]
    p = np.cross(d, e2); det = (e1 * p).sum(1)
    ok = np.abs(det) > 1e-12
    inv = np.where(ok, 1 / np.where(ok, det, 1), 0)
    tv = o - T[:, 0]; u = (tv * p).sum(1) * inv
    qv = np.cross(tv, e1); v = (qv * d).sum(1) * inv; t = (qv * e2).sum(1) * inv
    m = ok & (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
    order = np.argsort(t[m])
    return t[m][order], np.nonzero(m)[0][order]


cushion = seat[("asiento_conductor", 2559)]
back = seat[("asiento_conductor", 3192)]
seat_tris = np.vstack([pr.pos[pr.idx[m]] for _, pr, m in groups["INT_asiento_conductor"]])
seat_x = (back[:, 0].min() + back[:, 0].max()) / 2
cz = (cushion[:, 2].min() + cushion[:, 2].max()) / 2
t, _ = ray_hits(seat_tris, np.array([seat_x, cushion[:, 1].max() + 5, cz]), np.array([0.0, -1.0, 0.0]))
assert len(t), "no cushion surface"
seat_surface = cushion[:, 1].max() + 5 - t[0]
eye_y = seat_surface + EYE_ABOVE_SEAT / scale
near = back[np.abs(back[:, 1] - eye_y) < 0.12 / scale]
front = (near if len(near) else back)[:, 2].max()
eye = np.array([c[0], eye_y, front + 0.17 / scale])
P = np.eye(4); P[:3, 3] = eye
pivots["DriverEye"] = P
# cab light marker: middle of the cab, 0.35 m under the headliner, between dashboard and rear wall
roof = np.vstack([pr.pos[pr.idx[m]].reshape(-1, 3) for _, pr, m in groups["INT_techo"]])
lin = np.vstack([pr.pos[pr.idx[m]].reshape(-1, 3) for _, pr, m in groups["INT_salpicadero"] + groups["INT_pared_trasera"]])
cab_light = np.array([0.0, roof[:, 1].min() - 0.35 / scale, (lin[:, 2].min() + lin[:, 2].max()) / 2])

# ---------------------------------------------------------------- dashboard panels (V2 textures)
# The model has no instrument cluster, screen or switch geometry: its dashboard face (~34 cm high
# from the driver's eye, two rows of large facets) carries a low-resolution photo baked into the
# atlas (texels u 800..875, v 0..175). Three new thin panels are laid on it, each with its own
# 0..1 UVs and own image:
#   PANEL_cuadro: instrument cluster, seen through the top opening of the steering wheel;
#   PANEL_gps:    GPS screen shell, on the screen of the photo;
#   PANEL_mandos: driver control panel (switches), below the screen (centre stack).
# Each panel is a grid projected from the driver's eye onto the face (so it follows the facets and
# looks undistorted from the seat), PANEL_OFFSET in front of it. The atlas UVs are not touched.
V2_DIR = sys.argv[3] if len(sys.argv) > 3 else None
PANEL_OFFSET = 0.004   # m in front of the dashboard surface
CLUSTER_H = 0.14       # m (2:1 -> 0.28 m wide, a truck cluster)
CLUSTER_SIGHT_R = 0.14 # m from the steering wheel centre: middle of its top opening (hub ~0.09, rim ~0.19)
GPS_H = 0.12           # m (1024:600 -> 0.205 m wide, about 9")
MANDOS_H = 0.10        # m (2:1 -> 0.20 m wide)
PANEL_GAP = 0.015      # m between the GPS screen and the control panel
PANEL_GRID = (24, 6)
panels = {}            # name -> (pos[n,3], nrm[n,3], uv[n,2], idx[m,3], image file)
if V2_DIR:
    face = []
    for nm in ("INT_salpicadero", "INT_cuadro_instrumentos"):
        for _, pr, m in groups[nm]:
            tri = pr.pos[pr.idx[m]]
            uvc = pr.uv[pr.idx[m]].mean(1) * 2048
            k = (uvc[:, 0] > 800) & (uvc[:, 0] < 875) & (uvc[:, 1] < 175)
            face.append((tri[k], pr.uv[pr.idx[m]][k]))
    FT = np.vstack([f[0] for f in face]); FUV = np.vstack([f[1] for f in face])
    assert len(FT) == 19, ("dashboard band", len(FT))
    fn_ = np.cross(FT[:, 1] - FT[:, 0], FT[:, 2] - FT[:, 0])
    fn_ /= np.linalg.norm(fn_, axis=1, keepdims=True)
    fn_ *= np.where(((eye - FT.mean(1)) * fn_).sum(1) > 0, 1, -1)[:, None]   # towards the driver

    def face_hit(target):
        d = target - eye; d /= np.linalg.norm(d)
        t, ids = ray_hits(FT, eye, d)
        return (eye + d * t[0], fn_[ids[0]]) if len(t) else (None, None)

    # the baked screen of the photo: bluish texels of the band -> their mean UV -> 3D on the band
    import io
    from PIL import Image
    src_img = g["images"][g["textures"][g["materials"][MAT["New_Material01"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]]
    bv = g["bufferViews"][src_img["bufferView"]]
    atlas = np.asarray(Image.open(io.BytesIO(b[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]])).convert("RGB")).astype(int)
    assert atlas.shape == (2048, 2048, 3)
    blk = atlas[0:175, 800:875]
    yy, xx = np.nonzero((blk[:, :, 2] > blk[:, :, 0] + 40) & (blk[:, :, 2] > 90))
    assert len(yy) > 30, "baked screen not found"
    suv = np.array([xx.mean() + 800, yy.mean()]) / 2048
    screen = None
    for tri, tuv in zip(FT, FUV):
        A = np.c_[tuv[1] - tuv[0], tuv[2] - tuv[0]]
        if abs(np.linalg.det(A)) < 1e-12:
            continue
        l1, l2 = np.linalg.solve(A, suv - tuv[0])
        if l1 >= -0.02 and l2 >= -0.02 and l1 + l2 <= 1.02:
            screen = tri[0] + l1 * (tri[1] - tri[0]) + l2 * (tri[2] - tri[0])
            break
    assert screen is not None, "baked screen position"

    def make_panel(name, image, aspect, C, N, H):
        """Panel of height H (m) and width H*aspect centred on the dashboard point C (normal N)."""
        H = H / scale; Wd = H * aspect
        U = np.array([-1.0, 0.0, 0.0]); U -= N * (U @ N); U /= np.linalg.norm(U)   # driver's right
        Vv = np.cross(N, U)                                                       # up the face
        nu, nv = PANEL_GRID
        pos, nrm, uv = [], [], []
        for j in range(nv + 1):
            for i in range(nu + 1):
                q = C + U * (Wd * (i / nu - 0.5)) + Vv * (H * (j / nv - 0.5))
                h, n = face_hit(q)
                assert h is not None, (name, "grid point off the dashboard face", i, j)
                d = h - eye; d /= np.linalg.norm(d)
                pos.append(h - d * (PANEL_OFFSET / scale) / max(-(d @ n), 0.3))
                nrm.append(N)   # one normal: the face is faceted, the panel shades evenly
                uv.append((i / nu, 1.0 - j / nv))   # glTF: v = 0 at the top of the image
        idx = []
        for j in range(nv):
            for i in range(nu):
                a_ = j * (nu + 1) + i
                b_, c_, d_ = a_ + 1, a_ + nu + 1, a_ + nu + 2
                idx += [(a_, c_, b_), (b_, c_, d_)]
        panels[name] = (np.array(pos), np.array(nrm), np.array(uv), np.array(idx), image)
        return U, Vv

    # cluster: centred on the sight line through the middle of the steering wheel's top opening
    # (between the hub top and the rim, CLUSTER_SIGHT_R from the wheel centre), CLUSTER_H tall
    C, N = face_hit(c + Y * (CLUSTER_SIGHT_R / scale))
    assert C is not None, "cluster: no dashboard face behind the steering wheel opening"
    make_panel("PANEL_cuadro", "scania_instrument_cluster_texture_2048x1024.png", 2.0, C, N, CLUSTER_H)
    # GPS screen: centred on the screen baked into the dashboard photo
    C, N = face_hit(screen)
    assert C is not None, "gps: baked screen not on the dashboard face"
    U, Vv = make_panel("PANEL_gps", "scania_gps_screen_shell_1024x600.png", 1024 / 600, C, N, GPS_H)
    # control panel: right below the GPS screen (centre stack), PANEL_GAP below the middle of the
    # screen's bottom edge as laid on the face (the face bends there, so not from the screen centre)
    bottom_mid = panels["PANEL_gps"][0][PANEL_GRID[0] // 2]
    C2, N2 = face_hit(bottom_mid - Vv * ((PANEL_GAP + MANDOS_H / 2) / scale))
    assert C2 is not None, "control panel: below the GPS screen is off the dashboard face"
    make_panel("PANEL_mandos", "scania_dashboard_controls_decal_2048x1024.png", 2.0, C2, N2, MANDOS_H)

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


materials = [dict(m) for m in g["materials"]] + list(new_mats.values())
MATI = {m["name"]: i for i, m in enumerate(materials)}
meshes, nodes, children = [], [], []
report = {}
for name in sorted(groups):
    piv = pivots.get(name, np.eye(4))
    inv = np.linalg.inv(piv)
    prs = []
    tris = 0
    for mat, pr, m in groups[name]:
        idx = pr.idx[m]
        used, remap = np.unique(idx, return_inverse=True)
        pos = (pr.pos[used] @ inv[:3, :3].T + inv[:3, 3]).astype(np.float32)
        nr = (pr.nrm[used] @ piv[:3, :3]).astype(np.float32)  # rotation only: R^T n
        uv = pr.uv[used].astype(np.float32)
        ind = remap.reshape(-1).astype(np.uint32)
        prs.append({"attributes": {"POSITION": blob(pos, 34962, 5126, "VEC3", True),
                                   "NORMAL": blob(nr, 34962, 5126, "VEC3"),
                                   "TEXCOORD_0": blob(uv, 34962, 5126, "VEC2")},
                    "indices": blob(ind, 34963, 5125, "SCALAR"),
                    "material": MATI[mat] if isinstance(mat, str) else mat, "mode": 4})
        tris += len(idx)
    meshes.append({"name": name, "primitives": prs})
    nd = {"name": name, "mesh": len(meshes) - 1}
    q = piv[:3, :3]
    if not np.allclose(q, np.eye(3)):
        # rotation matrix -> quaternion (x, y, z, w)
        w = np.sqrt(max(0.0, 1 + q[0, 0] + q[1, 1] + q[2, 2])) / 2
        x = np.copysign(np.sqrt(max(0.0, 1 + q[0, 0] - q[1, 1] - q[2, 2])) / 2, q[2, 1] - q[1, 2])
        y = np.copysign(np.sqrt(max(0.0, 1 - q[0, 0] + q[1, 1] - q[2, 2])) / 2, q[0, 2] - q[2, 0])
        z = np.copysign(np.sqrt(max(0.0, 1 - q[0, 0] - q[1, 1] + q[2, 2])) / 2, q[1, 0] - q[0, 1])
        nd["rotation"] = [float(x), float(y), float(z), float(w)]
    if not np.allclose(piv[:3, 3], 0):
        nd["translation"] = [float(v) for v in piv[:3, 3]]
    nodes.append(nd)
    children.append(len(nodes) - 1)
    report[name] = tris
# panels: own materials and UVs; their images are copied byte-identical to textures_v2/ and put on
# by the game (TruckModel), not referenced here: images referenced from the glTF for these panels
# hung the game's first frame on the Mobile renderer (worker-thread deadlock while loading).
panel_images = []
if V2_DIR:
    os.makedirs(os.path.join(OUT, "textures_v2"), exist_ok=True)
    for f in sorted(os.listdir(V2_DIR)):
        if f.endswith(".png"):
            open(os.path.join(OUT, "textures_v2", f), "wb").write(open(os.path.join(V2_DIR, f), "rb").read())
for name in sorted(panels):
    pos, nrm, uv, idx, image = panels[name]
    materials.append({"name": name, "doubleSided": True, "extras": {"image": "textures_v2/" + image},
                      "pbrMetallicRoughness": {"baseColorFactor": [0.1, 0.11, 0.12, 1.0],
                                               "metallicFactor": 0.0, "roughnessFactor": 0.6}})
    meshes.append({"name": name, "primitives": [{"attributes": {
        "POSITION": blob(pos.astype(np.float32), 34962, 5126, "VEC3", True),
        "NORMAL": blob(nrm.astype(np.float32), 34962, 5126, "VEC3"),
        "TEXCOORD_0": blob(uv.astype(np.float32), 34962, 5126, "VEC2")},
        "indices": blob(idx.reshape(-1).astype(np.uint32), 34963, 5125, "SCALAR"),
        "material": len(materials) - 1, "mode": 4}]})
    nodes.append({"name": name, "mesh": len(meshes) - 1})
    children.append(len(nodes) - 1)
nodes.append({"name": "DriverEye", "translation": [float(v) for v in eye]})
children.append(len(nodes) - 1)
nodes.append({"name": "CabLight", "translation": [float(v) for v in cab_light]})
children.append(len(nodes) - 1)
nodes.append({"name": "ScaniaInterior", "children": children})

# images: written out byte-identical next to the glTF
os.makedirs(os.path.join(OUT, "textures"), exist_ok=True)
images = []
for i, im in enumerate(g["images"]):
    bv = g["bufferViews"][im["bufferView"]]
    data = b[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]]
    users = [m["name"] for m in g["materials"] for t in [m.get("pbrMetallicRoughness", {}).get("baseColorTexture")]
             if t and g["textures"][t["index"]]["source"] == i]
    fn = "textures/img%d_%s.%s" % (i, users[0] if users else "unused", "jpg" if im["mimeType"] == "image/jpeg" else "png")
    open(os.path.join(OUT, fn), "wb").write(data)
    images.append({"uri": fn, "name": os.path.basename(fn)})

out = {
    "asset": {"version": "2.0", "generator": "truck_inspection/tools/cabina/build_scania_interior.py",
              "extras": dict(g["asset"].get("extras", {}),
                             derived="Regrouped for the game from the unmodified original "
                                     "(source_originals/scania_truckinterior/scania_truckinterior.glb): "
                                     "same triangles/UVs/images; wheels, steering wheel and 11 interior "
                                     "parts split into own nodes; interior materials non-metallic.")},
    "extensionsUsed": g.get("extensionsUsed", []),
    "scene": 0, "scenes": [{"name": "ScaniaInterior", "nodes": [len(nodes) - 1]}],
    "nodes": nodes, "meshes": meshes, "materials": materials,
    "textures": g["textures"], "samplers": g.get("samplers", []), "images": images,
    "accessors": accs, "bufferViews": views,
    "buffers": [{"uri": "scene.bin", "byteLength": len(binbuf)}],
}
open(os.path.join(OUT, "scene.bin"), "wb").write(bytes(binbuf))
json.dump(out, open(os.path.join(OUT, "scene.gltf"), "w"), indent=1)
total = sum(len(p.idx) for p in prims)
assert sum(report.values()) == total, (sum(report.values()), total)
print("triangles: %d (original %d)" % (sum(report.values()), total))
for k in sorted(report):
    print("  %-34s %7d" % (k, report[k]))
print("scale (m/unit): %.5f   wheel radii (units): %s" % (scale, {k: round(v, 3) for k, v in radius.items()}))
print("steering wheel centre:", np.round(c, 3), " column axis (local +Z):", np.round(Z, 3))
print("cab light (units):", np.round(cab_light, 3))
print("steering wheel rim: radius %.3f m, fit residual %.1f mm; tilt %.1f deg moved the centre %s cm" % (
    rim_r * scale, rim_res * scale * 1000, COLUMN_TILT_DEG, np.round((c - c_untilted) * scale * 100, 1)))
print("seat surface (units): %.3f  eye above it: %.2f m" % (seat_surface, EYE_ABOVE_SEAT))
for name in sorted(panels):
    pp = panels[name][0]
    print("%s: centre %s units, size %.3f x %.3f m (%d triangles)" % (
        name, np.round(pp.mean(0), 3), np.ptp(pp[:, 0]) * scale, np.ptp(pp[:, 1]) * scale, len(panels[name][3])))
print("driver eye (units):", np.round(eye, 3), " backrest front at eye height:", round(float(front), 3))
