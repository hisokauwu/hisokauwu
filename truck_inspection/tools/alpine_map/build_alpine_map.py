#!/usr/bin/env python3
"""Swiss Alpine map (17 Dec 2026): builds the game world's data from the owner's single picture
"Swiss Alpine Map - Truck Simulator" (source_originals/alpine_map/mapa_alpino_suizo.png).

The picture is a bird's-eye painting of a 70 km x 60 km map (its own caption), 1672 x 941 px: so
one picture pixel is 41.9 m east-west and 63.8 m north-south (the painting is seen at a slant and
squeezed north-south). The builder first stretches it to a top view of 1750 x 1500 px at 40 m per
pixel (RECT_W x RECT_H, M_PER_PX), so the world, the big map and the minimap share one frame:
X east, Z south, origin at the picture's top-left corner. All the hand-placed points below are in
the ORIGINAL picture's pixels and are converted on load (rp()).

From the picture:
  roads       every road is traced along the painted road (path search over a road mask, between
              hand-placed junctions and via points): highways (wide grey, "Autopista"), main and
              secondary roads, the tunnels (5 portals) and the two dams
  towns       Bergtal, Alpingen, Rothenbach, Edelbach, Seeberg, Matterfeld (their name labels)
  sites       the picture's symbols: 13 fuel stations, 9 garages (two side by side at Seeberg make
              one), 5 construction zones (earth transport)
  land        lakes and rivers (blue), snow and rock (the peaks), forest, meadows, fields; the
              title, legend, scale bar, north arrow, labels and symbols are painted out
  heights     valley floors from the road grades; the peaks rise where the picture paints rock and
              snow; the forested rim of the map is hill country

Writes (into the data folder given, normally data/alpine_map):
  alpine_map.json      places, sites, labels, nodes, roads, segments (polylines in metres),
                       tunnels, dams, land cover (RLE)  — read by MasterWorld
  alpine_terrain.json  height grids, the dams, the tunnel ridges  — read by MasterTerrainModel
  terrain_color.png    the land's colour without the painted roads, labels and symbols
  map_big.png          the picture as a top view (the in-game full map)
and docs pictures (trace overlay, height map) into the docs folder given.

python3 tools/alpine_map/build_alpine_map.py source_originals/alpine_map data/alpine_map docs/alpine_map
Needs numpy, scipy, Pillow.
"""
import base64
import gzip
import heapq
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

SRC_W, SRC_H = 1672, 941
MAP_W_M, MAP_H_M = 70000.0, 60000.0
M_PER_PX = 40.0
W_PX, H_PX = int(MAP_W_M / M_PER_PX), int(MAP_H_M / M_PER_PX)  # 1750 x 1500


def rp(p):
    """Original picture px -> top-view px."""
    return (p[0] * W_PX / SRC_W, p[1] * H_PX / SRC_H)


# ------------------------------------------------------------------ the picture (21 Dec 2026)
# The owner's second picture: its overlays, water, peaks, places, symbols and the road network,
# traced by hand on it (tools/alpine_map/picture_v2.py, original picture px).
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from picture_v2 import (SRC_NAME, OVERLAYS, CLOUDS, LABEL_BOXES, WATER_ZONES, PEAKS, TOWNS, FUEL, GARAGES,  # noqa: E402
                        CONSTRUCTION, DAMS, NODES, ROADS, TUNNELS, LABELS)
NODE_H = {}
FLYOVERS = []  # crossings where one road passes over the other (top-view px)
DEAD_ENDS = []
WIDE_ORIG = None  # the highways' wide grey bands (original px), set by load_picture
ASPHALT_ORIG = None  # the picture's asphalt (original px), set by load_picture
CROSS_FLY = []  # crossings left as flyovers (metres)
SITE_MAX_ROAD_M = 2600.0  # a fuel or garage symbol farther from every road is left out
GRADE = {"highway": 0.045, "main": 0.06, "secondary": 0.07, "rural": 0.08, "dirt": 0.09}
LINKS = []


def _conv():
    """Every point of the network to top-view px (in place)."""
    global NODES, ROADS, TUNNELS, FLYOVERS
    NODES = {k: rp(v) for k, v in NODES.items()}
    ROADS = [(a, b, c, [s if isinstance(s, str) else rp(s) for s in seq]) for a, b, c, seq in ROADS]
    TUNNELS = [(r, n, rp(a), rp(b)) for r, n, a, b in TUNNELS]
    FLYOVERS = [rp(f) for f in FLYOVERS]


def load_network(high_orig):
    """The hand-traced network; the wanted node heights from the land around (valleys low, near
    the peaks higher)."""
    # each junction onto the centre line of the painted asphalt next to it (within 5 px)
    if ASPHALT_ORIG is not None:
        from skimage.morphology import skeletonize
        sk = skeletonize(ASPHALT_ORIG)
        ys, xs = np.nonzero(sk)
        moved = []
        for k, (x, y) in list(NODES.items()):
            d2 = (xs - x) ** 2 + (ys - y) ** 2
            i = int(np.argmin(d2))
            if 0.5 < d2[i] <= 25.0:
                NODES[k] = (float(xs[i]), float(ys[i]))
                moved.append("%s %.1f" % (k, math.sqrt(d2[i])))
        print("junctions onto the painted asphalt's centre: %s" % ", ".join(moved))
    # wanted heights: 560 m in the open valleys, up to ~1 200 m by the peaks and the map's rim
    for k, (x, y) in NODES.items():
        hv = float(high_orig[min(max(int(y), 0), high_orig.shape[0] - 1), min(max(int(x), 0), high_orig.shape[1] - 1)])
        NODE_H[k] = 560.0 + 650.0 * hv
    for rid, _n, _c, seq in ROADS:
        for s in seq:
            assert not isinstance(s, str) or s in NODES, (rid, s)
    print("network of the picture: %d nodes, %d roads (%s), %d tunnels" % (
        len(NODES), len(ROADS), {c: sum(1 for r in ROADS if r[2] == c) for c in ("highway", "main", "secondary", "dirt")}, len(TUNNELS)))
    _conv()


def px_to_m(p):
    return (float(p[0]) * M_PER_PX, float(p[1]) * M_PER_PX)


# ------------------------------------------------------------------ masks
# ------------------------------------------------------------------ path search
def astar(cost, a, b, corr):
    H, W = cost.shape
    a = (min(max(int(round(a[1])), 0), H - 1), min(max(int(round(a[0])), 0), W - 1))
    b = (min(max(int(round(b[1])), 0), H - 1), min(max(int(round(b[0])), 0), W - 1))
    g = {a: 0.0}
    prev = {}
    pq = [(0.0, a)]
    steps = [(-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0), (-1, -1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (1, 1, 1.414)]
    while pq:
        f, u = heapq.heappop(pq)
        if u == b:
            break
        gu = g[u]
        if f - math.hypot(u[0] - b[0], u[1] - b[1]) > gu + 1e-6:
            continue
        for dy, dx, l in steps:
            v = (u[0] + dy, u[1] + dx)
            if not (0 <= v[0] < H and 0 <= v[1] < W) or not corr[v]:
                continue
            ng = gu + l * cost[v]
            if ng < g.get(v, 1e18):
                g[v] = ng
                prev[v] = u
                heapq.heappush(pq, (ng + math.hypot(v[0] - b[0], v[1] - b[1]), v))
    path = [b]
    while path[-1] != a:
        path.append(prev[path[-1]])
    return [(x, y) for y, x in path[::-1]]


def remove_loops(pts, reach=80):
    """The search can run out to a via point and back on the same line: cut such loops."""
    out = []
    for p in pts:
        cut = -1
        for k in range(max(0, len(out) - reach), len(out) - 3):
            q = out[k]
            if abs(q[0] - p[0]) <= 1 and abs(q[1] - p[1]) <= 1:
                cut = k
                break
        if cut >= 0:
            out = out[:cut + 1]
        else:
            out.append(p)
    return out


def smooth_px(pts, it=3):
    a = np.array(pts, np.float64)
    if len(a) < 5:
        return a
    for _ in range(it):
        b = a.copy()
        b[1:-1] = 0.25 * a[:-2] + 0.5 * a[1:-1] + 0.25 * a[2:]
        a = b
    return a


def resample(a, step):
    d = np.r_[0.0, np.cumsum(np.hypot(*np.diff(a, axis=0).T))]
    n = max(int(d[-1] / step), 1)
    s = np.linspace(0.0, d[-1], n + 1)
    return np.c_[np.interp(s, d, a[:, 0]), np.interp(s, d, a[:, 1])], s


def rdp(a, eps):
    if len(a) < 3:
        return a
    stack = [(0, len(a) - 1)]
    keep = np.zeros(len(a), bool)
    keep[0] = keep[-1] = True
    while stack:
        i, j = stack.pop()
        if j <= i + 1:
            continue
        p, q = a[i], a[j]
        v = q - p
        L = math.hypot(*v) or 1e-9
        seg = a[i + 1:j]
        d = np.abs(v[0] * (seg[:, 1] - p[1]) - v[1] * (seg[:, 0] - p[0])) / L
        k = int(np.argmax(d))
        if d[k] > eps:
            keep[i + 1 + k] = True
            stack.append((i, i + 1 + k))
            stack.append((i + 1 + k, j))
    return a[keep]


def _cum(m):
    return np.r_[0.0, np.cumsum(np.hypot(*np.diff(m, axis=0).T))]


def _point_at(m, d):
    c = _cum(m)
    return np.array([np.interp(d, c, m[:, 0]), np.interp(d, c, m[:, 1])])


def _poly_dist(p, m):
    """Distance from p to the polyline m."""
    a, b = m[:-1], m[1:]
    ab = b - a
    t = np.clip(((p - a) * ab).sum(1) / np.maximum((ab * ab).sum(1), 1e-9), 0.0, 1.0)
    c = a + ab * t[:, None]
    return float(np.min(np.hypot(*(p - c).T)))


FAIR_R = {"highway": 170.0, "main": 120.0, "secondary": 80.0, "rural": 60.0, "dirt": 50.0}


def unzig(m):
    """The 1-pixel staircase of the traces left small back-and-forth steps (a few metres back,
    then on) after the smoothing: drop the points where the line turns by more than 50 degrees
    within one 8 m step, then smooth gently (ends kept), and resample at 8 m."""
    for _ in range(6):
        if len(m) < 5:
            break
        d1 = m[1:-1] - m[:-2]
        d2 = m[2:] - m[1:-1]
        cosang = (d1 * d2).sum(1) / np.maximum(np.hypot(*d1.T) * np.hypot(*d2.T), 1e-9)
        bad = np.r_[False, cosang < math.cos(math.radians(50.0)), False]
        if not bad.any():
            break
        m = m[~bad]
    for _ in range(4):
        if len(m) < 5:
            break
        b = m.copy()
        b[1:-1] = 0.25 * m[:-2] + 0.5 * m[1:-1] + 0.25 * m[2:]
        m = b
    m, _ = resample(m, 8.0)
    return m


def defold(m, look=300.0):
    """(21 Dec 2026) A line that comes back on itself within `look` metres of arc (a fold the passes
    before left near a node: there the asphalt would lie over itself) loses the loop: from the
    point before it straight to the point after it. A real hairpin bend (chord over a third of
    its arc) is kept. The ends stay where they are."""
    for _ in range(20):
        c = _cum(m)
        cut = None
        for i in range(len(m) - 2):
            j = i + 2
            while j < len(m) and c[j] - c[i] <= look:
                arc = c[j] - c[i]
                if arc > 40.0 and np.hypot(*(m[j] - m[i])) < 0.33 * arc:
                    cut = (i, j)
                j += 1
            if cut:
                break
        if not cut:
            return m
        i, j = cut
        m = np.vstack([m[:i + 1], m[j:]])
        m, _ = resample(m, 8.0)
    return m


HALF_W = {"highway": 12.0, "main": 6.5, "secondary": 5.0, "rural": 4.0, "dirt": 3.5}


def separate_roads(lines, node_xy):
    """IMAGE 2 draws some roads in one band for a while (a secondary road running beside the
    highway) and the traces then run on top of each other. Where a road of lower rank comes within
    the other's paved width plus its own and a 26 m gap (verges and a bank between) (away from the nodes they share), its line is
    pushed out sideways to that distance, on the side where it mostly runs. Real crossings (the
    road changes sides) are reported: they stay crossings."""
    rank = {"highway": 3, "main": 2, "secondary": 1, "rural": 0, "dirt": -1}
    ids = sorted(lines, key=lambda k: (-rank[lines[k]["cat"]], k))
    pos = {}
    for sid, ln in lines.items():
        pos[sid] = [np.array(node_xy.get(ln["a"], ln["m"][0])), np.array(node_xy.get(ln["b"], ln["m"][-1]))]
    moved = 0
    crossings = []
    for i, hi in enumerate(ids):
        H = lines[hi]["m"]
        lo_b = H.min(0) - 60.0
        hi_b = H.max(0) + 60.0
        for lo in ids[i + 1:]:
            if lines[lo]["road"] == lines[hi]["road"]:
                continue
            L = lines[lo]["m"]
            if (L.max(0) < lo_b).any() or (L.min(0) > hi_b).any():
                continue
            C = HALF_W[lines[hi]["cat"]] + HALF_W[lines[lo]["cat"]] + 26.0  # verges and a bank between
            shared = [p for p in pos[hi] for q in pos[lo] if np.hypot(*(p - q)) < 1.0]
            # signed distance of every point of L to H (nearest segment)
            a, b = H[:-1], H[1:]
            ab = b - a
            l2 = np.maximum((ab * ab).sum(1), 1e-9)
            sd = np.zeros(len(L))
            nrm = np.zeros((len(L), 2))
            for k, p in enumerate(L):
                t = np.clip(((p - a) * ab).sum(1) / l2, 0.0, 1.0)
                c = a + ab * t[:, None]
                d = np.hypot(*(p - c).T)
                j = int(np.argmin(d))
                n = np.array([-ab[j][1], ab[j][0]]) / math.sqrt(l2[j])
                side = np.sign(((p - c[j]) * n).sum()) or 1.0
                sd[k] = d[j] * side
                nrm[k] = n
            # the zone where the two lines are close (2.5 x the clearance: a road weaving along the
            # other is one run, not many)
            near = np.abs(sd) < 2.5 * C
            for p in shared:
                near &= np.hypot(*(L - p).T) > 150.0
            if not near.any():
                continue
            k = 0
            while k < len(L):
                if not near[k]:
                    k += 1
                    continue
                e = k
                while e + 1 < len(L) and near[e + 1]:
                    e += 1
                before = np.sign(sd[k - 1]) if k > 0 else 0.0
                after = np.sign(sd[e + 1]) if e + 1 < len(L) else 0.0
                if before == 0.0:
                    before = after or (np.sign(sd[k:e + 1].sum()) or 1.0)
                if after == 0.0:
                    after = before
                # where the side changes: one crossing, at the sign change nearest the run's middle
                cut = e + 1
                if before != after:
                    zc = [q for q in range(k, e) if np.sign(sd[q]) != np.sign(sd[q + 1])] or [(k + e) // 2]
                    cut = min(zc, key=lambda q: abs(q - (k + e) / 2.0)) + 1
                    crossings.append((hi, lo, [round(float(v)) for v in L[cut - 1]]))
                for q in range(k, e + 1):
                    side = before if q < cut else after
                    if side * sd[q] < C:
                        L[q] = L[q] + nrm[q] * (side * C - sd[q])
                        moved += 1
                k = e + 1
            lines[lo]["m"] = L
    print("roads apart: %d points moved off a higher road; crossings without a junction: %d %s" % (moved, len(crossings), crossings))
    return crossings


def _seg_inter(p1, p2, p3, p4):
    d = (p2[0] - p1[0]) * (p4[1] - p3[1]) - (p2[1] - p1[1]) * (p4[0] - p3[0])
    if abs(d) < 1e-9:
        return None
    t = ((p3[0] - p1[0]) * (p4[1] - p3[1]) - (p3[1] - p1[1]) * (p4[0] - p3[0])) / d
    u = ((p3[0] - p1[0]) * (p2[1] - p1[1]) - (p3[1] - p1[1]) * (p2[0] - p1[0])) / d
    if 0.0 <= t <= 1.0 and 0.0 <= u <= 1.0:
        return t, u
    return None


def untangle(lines, max_d=450.0):
    """Two roads that leave one node side by side (a highway fork drawn along one painted band)
    can cross each other just after it. There their first stretches are swapped: each keeps its
    own far end, they touch at the crossing point and part again, no crossing."""
    fixed = 0
    seen = set()
    for _ in range(40):
        done = True
        ids = list(lines)
        for i, s1 in enumerate(ids):
            for s2 in ids[i + 1:]:
                l1, l2 = lines[s1], lines[s2]
                for n in {l1["a"], l1["b"]} & {l2["a"], l2["b"]}:
                    if (s1, s2, n) in seen:
                        continue
                    A = l1["m"] if l1["a"] == n else l1["m"][::-1]
                    B = l2["m"] if l2["a"] == n else l2["m"][::-1]
                    cA, cB = _cum(A), _cum(B)
                    hit = None
                    for k in range(1, len(A) - 1):
                        if cA[k] > max_d:
                            break
                        if cA[k] < 30.0:
                            continue
                        for j in range(1, len(B) - 1):
                            if cB[j] > max_d:
                                break
                            r = _seg_inter(A[k], A[k + 1], B[j], B[j + 1])
                            if r is not None:
                                hit = (k, j, A[k] + (A[k + 1] - A[k]) * r[0])
                                break
                        if hit:
                            break
                    if not hit:
                        continue
                    k, j, x = hit
                    nA = np.vstack([B[:j + 1], x[None, :], A[k + 1:]])
                    nB = np.vstack([A[:k + 1], x[None, :], B[j + 1:]])
                    nA, _ = resample(nA, 8.0)
                    nB, _ = resample(nB, 8.0)
                    l1["m"] = nA if l1["a"] == n else nA[::-1]
                    l2["m"] = nB if l2["a"] == n else nB[::-1]
                    fixed += 1
                    seen.add((s1, s2, n))
                    done = False
                    break
        if done:
            break
    print("untangled: %d crossings next to a shared node" % fixed)


def relocate_tips(lines, node_xy):
    """A node placed off the real meeting point (the owner's strokes overlap there): two of its
    roads leave it side by side for 60 m or more, then part. The node moves to where they part,
    their shared stubs go; a road leaving the same way is cut to where it leaves the shared
    stretch, a road leaving the other way is carried along the stretch to the new place."""
    S = 14.0
    moved = 0
    done_nodes = set()
    for _ in range(40):
        ends = {}
        for sid, ln in lines.items():
            ends.setdefault(ln["a"], []).append(sid)
            ends.setdefault(ln["b"], []).append(sid)
        best = None
        for n, sids in ends.items():
            if len(sids) < 2 or len(set(sids)) < len(sids) or n in done_nodes:
                continue
            others = [lines[x]["b"] if lines[x]["a"] == n else lines[x]["a"] for x in sids]
            if len(set(others)) < len(others):
                continue  # two roads between the same two nodes (a loop): left as drawn
            found_p = []
            outs = {sid: (lines[sid]["m"] if lines[sid]["a"] == n else lines[sid]["m"][::-1]) for sid in sids}
            for i, s1 in enumerate(sids):
                for s2 in sids[i + 1:]:
                    A, B = outs[s1], outs[s2]
                    cA = _cum(A)
                    if cA[-1] < 400.0 or _cum(B)[-1] < 400.0:
                        continue
                    k = 1
                    while k < len(A) - 1 and cA[k] < 400.0 and _poly_dist(A[k], B[:max(int(np.searchsorted(_cum(B), 600.0)), 2)]) < S:
                        k += 1
                    if cA[k] < 60.0 or cA[k] >= 400.0:
                        continue
                    found_p.append((float(cA[k]), s1, s2, A[min(k, len(A) - 1)] - A[0]))
            if not found_p:
                continue
            found_p.sort(key=lambda t: -t[0])
            top = found_p[0]
            # pairs leaving the other way too: a crossing of two forks, left to detach
            if any(float(np.dot(t[3], top[3])) < 0.0 for t in found_p[1:]):
                continue
            if best is None or top[0] > best[3]:
                best = (n, top[1], top[2], top[0])
        if best is None:
            break
        n, s1, s2, o = best
        done_nodes.add(n)
        sids = ends[n]
        outs = {sid: (lines[sid]["m"] if lines[sid]["a"] == n else lines[sid]["m"][::-1]) for sid in sids}
        A, B = outs[s1], outs[s2]
        rank = {"highway": 3, "main": 2, "secondary": 1, "rural": 0, "dirt": -1}
        if rank[lines[s2]["cat"]] > rank[lines[s1]["cat"]]:
            s1, s2 = s2, s1
            A, B = B, A
        # the new place: on the higher road's own line (it stays straight, the other one meets it)
        Q = _point_at(A, o)
        shared = A[_cum(A) <= o]
        shared = np.vstack([shared, Q[None, :]])
        d_sh = shared[-1] - shared[0]
        for sid in sids:
            m = outs[sid]
            c = _cum(m)
            if sid in (s1, s2):
                new = np.vstack([Q[None, :], m[c > o + 8.0]])
            else:
                k = int(np.searchsorted(c, 40.0))
                d = m[min(k, len(m) - 1)] - m[0]
                if float(np.dot(d, d_sh)) > 0.5 * np.hypot(*d) * np.hypot(*d_sh):
                    # leaves the same way: from Q, out of the shared stretch's band
                    j = 1
                    while j < len(m) - 2 and c[j] < 400.0 and _poly_dist(m[j], shared) < S:
                        j += 1
                    new = np.vstack([Q[None, :], m[j:]])
                else:
                    # leaves the other way: carried along the stretch to Q
                    new = np.vstack([Q[None, :], shared[::-1][1:], m[1:]])
            new = resample(new, 8.0)[0]
            ln = lines[sid]
            ln["m"] = new if ln["a"] == n else new[::-1]
        node_xy[n] = Q
        moved += 1
        print("node %s moved %.0f m to where %s and %s part" % (n, o, lines[s1]["road"], lines[s2]["road"]))
    print("relocated nodes: %d" % moved)


def detach_parallel(order, lines, node_xy, roads):
    """Two roads drawn from one node in the same direction (the owner's stroke of a lesser road
    starting on a highway's stroke) both follow the same painted band out of it: the lesser one
    then lay inside the other's carriageway for 100 m or more (its collision 0.4 m under the
    highway's). Its join moves to where it leaves the other road: a T-junction there (a new node
    splitting the other road), a short slanted link out of it, then its own line."""
    rank = {"highway": 3, "main": 2, "secondary": 1, "rural": 0, "dirt": -1}
    # centre to centre where the two are apart (both carriageways and a strip of ground between)
    sep = {"highway": 30.0, "main": 20.0, "secondary": 16.0, "rural": 14.0, "dirt": 14.0}
    new_nodes = {}
    done = set()
    for _ in range(60):
        found = None
        for s_lo, lo in lines.items():
            for s_hi, hi in lines.items():
                if s_lo == s_hi or lo["road"] == hi["road"]:
                    continue
                if (rank[lo["cat"]], 0) >= (rank[hi["cat"]], 0) and not (lo["cat"] == hi["cat"] and _cum(lo["m"])[-1] < _cum(hi["m"])[-1]):
                    continue
                for n in {lo["a"], lo["b"]} & {hi["a"], hi["b"]}:
                    if (s_lo, s_hi, n) in done:
                        continue
                    A = lo["m"] if lo["a"] == n else lo["m"][::-1]
                    B = hi["m"] if hi["a"] == n else hi["m"][::-1]
                    cA, cB = _cum(A), _cum(B)
                    if cA[-1] < 300.0 or cB[-1] < 300.0:
                        continue
                    Bn = B[cB < 900.0]
                    if len(Bn) < 2:
                        continue
                    k60 = int(np.searchsorted(cA, 60.0))
                    if _poly_dist(A[k60], Bn) > 10.0:
                        continue  # they part at once: an ordinary fork
                    S = sep[hi["cat"]]
                    k = k60
                    while k < len(A) - 1 and cA[k] < 700.0 and _poly_dist(A[k], Bn) < S:
                        k += 1
                    if cA[k] >= 700.0 or k >= len(A) - 2:
                        continue
                    found = (s_lo, s_hi, n, A, B, cA, cB, k)
                    break
                if found:
                    break
            if found:
                break
        if not found:
            break
        s_lo, s_hi, n, A, B, cA, cB, k = found
        k0 = k
        done.add((s_lo, s_hi, n))
        lo, hi = lines[s_lo], lines[s_hi]
        # where A[k] is along B, less a slant: the junction, far enough from the node's own
        # junction that their mouths and flat spans stay apart; the lesser road then leaves from
        # further along its line (never back towards the node: no hook)
        min_from = {"highway": 160.0, "main": 110.0}.get(hi["cat"], 80.0)
        j = int(np.argmin(np.hypot(*(B - A[k]).T)))
        sj = max(cB[j] - 1.5 * sep[hi["cat"]], min_from)
        Bn = B[cB < 1200.0]
        cBn = cB[:len(Bn)]
        while k < len(A) - 3 and cA[k] < 700.0 and cBn[int(np.argmin(np.hypot(*(Bn - A[k]).T)))] < sj + 1.5 * sep[hi["cat"]]:
            k += 1
        if cA[k] >= 700.0 or k >= len(A) - 3:
            # no room for a T-junction away from the node (the two part at a wide angle soon after
            # it): a fork at the node instead, the lesser road straight from the node to where it
            # has left the other road (the game builds the fork's mouth there, as at every node)
            k = k0
            fan = resample(np.vstack([A[:1], A[k:]]), 8.0)[0]
            if lo["a"] == n:
                lo["m"] = fan
            else:
                lo["m"] = fan[::-1]
            print("fork at node %s: %s straight out of %s for %.0f m" % (n, lo["road"], hi["road"], cA[k]))
            continue
        jx = _point_at(B, sj)
        idx = int(np.searchsorted(cB, sj)) - 1
        name = "P%d" % (len(new_nodes) + 1)
        rp = np.array(roads[hi["road"]]["px"], np.float64) * M_PER_PX
        h = float(roads[hi["road"]]["h"][int(np.argmin(np.hypot(*(rp - jx).T)))])
        new_nodes[name] = (jx, h)
        node_xy[name] = jx
        # the other road: split at the junction (its own direction kept)
        first = np.vstack([B[:idx + 1], jx[None, :]])
        second = np.vstack([jx[None, :], B[idx + 1:]])
        if hi["a"] != n:
            first, second = second[::-1], first[::-1]
            seg_a, seg_b = (hi["a"], name), (name, hi["b"])
        else:
            seg_a, seg_b = (hi["a"], name), (name, hi["b"])
        rid = hi["road"]
        pos = order[rid].index(s_hi)
        na, nb = s_hi + "a", s_hi + "b"
        lines[na] = {"road": rid, "cat": hi["cat"], "a": seg_a[0], "b": seg_a[1], "m": resample(first, 8.0)[0]}
        lines[nb] = {"road": rid, "cat": hi["cat"], "a": seg_b[0], "b": seg_b[1], "m": resample(second, 8.0)[0]}
        del lines[s_hi]
        order[rid][pos:pos + 1] = [na, nb]
        # the lesser road: from the junction, slanting out to its own line
        newA = np.vstack([jx[None, :], A[k:]])
        newA = resample(newA, 8.0)[0]
        if lo["a"] == n:
            lo["a"], lo["m"] = name, newA
        else:
            lo["b"], lo["m"] = name, newA[::-1]
        print("detached %s from %s at node %s: it ran %.0f m inside it; now a junction %.0f m along it" % (lo["road"], rid, n, cA[k], sj))
    return new_nodes


def cross_cut(order, lines, node_xy, roads, reach=800.0):
    """(21 Dec 2026) A road that crosses another road within `reach` m (800) before the junction where it
    ends on it (it comes in from the wrong side): its junction moves to the crossing point (the other
    road is split there) and the stub beyond goes. Never a raised crossing next to a junction."""
    rank = {"highway": 3, "main": 2, "secondary": 1, "rural": 0, "dirt": -1}
    new_nodes = {}
    for _ in range(40):
        hit = None
        for s_lo, lo in lines.items():
            for end in ("a", "b"):
                n = lo[end]
                A = lo["m"] if end == "b" else lo["m"][::-1]  # A runs into n
                cA = _cum(A)
                L = cA[-1]
                for s_hi, hi in lines.items():
                    if s_hi == s_lo or hi["road"] == lo["road"] or n not in (hi["a"], hi["b"]):
                        continue
                    if rank[lo["cat"]] > rank[hi["cat"]]:
                        continue
                    # the other road's lines at n (the one ending there and the one going on)
                    for s_h2, h2 in lines.items():
                        if h2["road"] != hi["road"] or n not in (h2["a"], h2["b"]):
                            continue
                        B = h2["m"]
                        for k in range(len(A) - 2, 0, -1):
                            if L - cA[k] > reach:
                                break
                            for j in range(len(B) - 1):
                                r = _seg_inter(A[k - 1], A[k], B[j], B[j + 1])
                                if r is None:
                                    continue
                                x = A[k - 1] + (A[k] - A[k - 1]) * r[0]
                                if np.hypot(*(x - A[-1])) < 12.0:
                                    continue
                                hit = (s_lo, end, k, x, s_h2, j)
                                break
                            if hit:
                                break
                        if hit:
                            break
                    if hit:
                        break
                if hit:
                    break
            if hit:
                break
        if not hit:
            break
        s_lo, end, k, x, s_h2, j = hit
        lo, h2 = lines[s_lo], lines[s_h2]
        name = "C%d" % (len(new_nodes) + 1)
        rp_ = np.array(roads[h2["road"]]["px"], np.float64) * M_PER_PX
        h = float(roads[h2["road"]]["h"][int(np.argmin(np.hypot(*(rp_ - x).T)))])
        new_nodes[name] = (x, h)
        node_xy[name] = x
        # the lesser road: cut at the crossing, its end there
        A = lo["m"] if end == "b" else lo["m"][::-1]
        A = resample(np.vstack([A[:k], x[None, :]]), 8.0)[0]
        if end == "b":
            lo["b"], lo["m"] = name, A
        else:
            lo["a"], lo["m"] = name, A[::-1]
        # the other road: split at the crossing
        B = h2["m"]
        first = np.vstack([B[:j + 1], x[None, :]])
        second = np.vstack([x[None, :], B[j + 1:]])
        rid = h2["road"]
        pos = order[rid].index(s_h2)
        na, nb = s_h2 + "a", s_h2 + "b"
        lines[na] = {"road": rid, "cat": h2["cat"], "a": h2["a"], "b": name, "m": resample(first, 8.0)[0]}
        lines[nb] = {"road": rid, "cat": h2["cat"], "a": name, "b": h2["b"], "m": resample(second, 8.0)[0]}
        del lines[s_h2]
        order[rid][pos:pos + 1] = [na, nb]
        print("crossing before its junction: %s now meets %s at %s (%.0f m earlier)" % (lo["road"], rid, name, _cum(A)[-1] if False else 0.0))
    return new_nodes


def split_crossings(order, lines, node_xy, roads):
    """Where two roads still cross away from a node (IMAGE 2 draws them crossing), the crossing
    becomes a node of both: the game builds it as a crossroads (two T-junctions), never as two
    roads passing through each other. Not where one of them is in a tunnel there."""
    tun = []
    for troad, tname, a, b in TUNNELS:
        tun.append((troad, np.array(px_to_m(a)), np.array(px_to_m(b))))
    def in_tunnel(sid, x):
        ln = lines[sid]
        c = _cum(ln["m"])
        for troad, ta, tb in tun:
            if troad != ln["road"]:
                continue
            da = c[int(np.argmin(np.hypot(*(ln["m"] - ta).T)))]
            db = c[int(np.argmin(np.hypot(*(ln["m"] - tb).T)))]
            dx = c[int(np.argmin(np.hypot(*(ln["m"] - x).T)))]
            if min(da, db) - 30.0 <= dx <= max(da, db) + 30.0 and abs(db - da) > 50.0:
                return True
        return False
    new_nodes = {}
    found = True
    while found:
        found = False
        sids = [sid for rid in order for sid in order[rid]]
        for i, s1 in enumerate(sids):
            for s2 in sids[i + 1:]:
                l1, l2 = lines[s1], lines[s2]
                if l1["road"] == l2["road"]:
                    continue
                A, B = l1["m"], l2["m"]
                if (A.max(0) < B.min(0)).any() or (A.min(0) > B.max(0)).any():
                    continue
                shared = [node_xy.get(n, A[0] if n == l1["a"] else A[-1]) for n in {l1["a"], l1["b"]} & {l2["a"], l2["b"]}]
                ends = [A[0], A[-1], B[0], B[-1]]
                hit = None
                for k in range(len(A) - 1):
                    lo = np.minimum(A[k], A[k + 1])
                    hi = np.maximum(A[k], A[k + 1])
                    cand = np.nonzero((np.maximum(B[:-1], B[1:]) >= lo).all(1) & (np.minimum(B[:-1], B[1:]) <= hi).all(1))[0]
                    for j in cand:
                        r = _seg_inter(A[k], A[k + 1], B[j], B[j + 1])
                        if r is None:
                            continue
                        x = A[k] + (A[k + 1] - A[k]) * r[0]
                        if min([np.hypot(*(x - e)) for e in shared] + [1e9]) < 150.0 or min(np.hypot(*(x - e)) for e in ends) < 12.0:
                            continue
                        if in_tunnel(s1, x) or in_tunnel(s2, x):
                            continue
                        if (BRIDGE_ZONE is not None and BRIDGE_ZONE[min(int(x[1] / M_PER_PX), H_PX - 1), min(int(x[0] / M_PER_PX), W_PX - 1)]) \
                                or "highway" in (l1["cat"], l2["cat"]):
                            # the owner's yellow zones, and every crossing of a highway: the roads
                            # pass over each other (a highway never has a level crossing)
                            # the owner's yellow zone: the roads pass over each other, no junction
                            if not any(np.hypot(*(np.array(c) - x)) < 30.0 for c in CROSS_FLY):
                                CROSS_FLY.append((float(x[0]), float(x[1])))
                            continue
                        hit = (k, j, x)
                        break
                    if hit:
                        break
                if not hit:
                    continue
                k, j, x = hit
                name = "X%d" % (len(new_nodes) + 1)
                # the node's height: the road of higher rank's height there (the traced profile)
                rank = {"highway": 3, "main": 2, "secondary": 1, "rural": 0, "dirt": -1}
                top = l1 if rank[l1["cat"]] >= rank[l2["cat"]] else l2
                rp = np.array(roads[top["road"]]["px"], np.float64) * M_PER_PX
                h = float(roads[top["road"]]["h"][int(np.argmin(np.hypot(*(rp - x).T)))])
                new_nodes[name] = (x, h)
                node_xy[name] = x
                for sid, idx in ((s1, k), (s2, j)):
                    ln = lines[sid]
                    m = ln["m"]
                    first = np.vstack([m[:idx + 1], x[None, :]])
                    second = np.vstack([x[None, :], m[idx + 1:]])
                    rid = ln["road"]
                    pos = order[rid].index(sid)
                    na, nb = sid + "a", sid + "b"
                    lines[na] = {"road": rid, "cat": ln["cat"], "a": ln["a"], "b": name, "m": resample(first, 8.0)[0]}
                    lines[nb] = {"road": rid, "cat": ln["cat"], "a": name, "b": ln["b"], "m": resample(second, 8.0)[0]}
                    del lines[sid]
                    order[rid][pos:pos + 1] = [na, nb]
                found = True
                break
            if found:
                break
    print("crossings made junctions: %d %s" % (len(new_nodes), [(k, [round(float(v)) for v in xy], round(h)) for k, (xy, h) in new_nodes.items()]))
    return new_nodes


HAIRPIN_R = 22.0


def _hairpin(p0, p2, t0, t2, node):
    """A hairpin at a node: the two legs run back side by side (in IMAGE 2 often only 20-30 m
    apart), so a curve between them alone would turn on the spot. A half circle of at least
    HAIRPIN_R around the node's side, the legs flaring out to it where they are closer than that."""
    d = t0 - t2
    d /= max(np.hypot(*d), 1e-9)
    n = np.array([-d[1], d[0]])
    M = 0.5 * (p0 + p2)
    s0 = 1.0 if float(np.dot(p0 - M, n)) >= 0.0 else -1.0
    r = max(0.5 * abs(float(np.dot(p2 - p0, n))), HAIRPIN_R)
    F = max(float(np.dot(node - M, d)), max(float(np.dot(p0 - M, d)), float(np.dot(p2 - M, d))) + r + 16.0)
    C = M + d * (F - r)
    ang = np.linspace(0.0, math.pi, 24)
    arc = C[None, :] + np.outer(np.cos(ang), n * s0 * r) + np.outer(np.sin(ang), d * r)
    # the leg run-ins: from p0 / p2 along their tangents, then into the arc's ends
    a0 = arc[0] - d * min(r, 0.5 * max(float(np.dot(arc[0] - p0, d)), 0.0))
    a2 = arc[-1] - d * min(r, 0.5 * max(float(np.dot(arc[-1] - p2, d)), 0.0))
    pts = np.vstack([p0[None, :], (p0 + t0 * 12.0)[None, :], a0[None, :], arc, a2[None, :], (p2 - t2 * 12.0)[None, :], p2[None, :]])
    for _ in range(3):  # Chaikin, ends kept
        q = 0.75 * pts[:-1] + 0.25 * pts[1:]
        w = 0.25 * pts[:-1] + 0.75 * pts[1:]
        mid = np.empty((2 * len(q), 2))
        mid[0::2], mid[1::2] = q, w
        pts = np.vstack([pts[:1], mid[1:-1], pts[-1:]])
    out, _ = resample(pts, 8.0)
    return out


def fair_nodes(lines):
    """The A* traces run into each hand-placed node pixel from both sides, so a road passing through
    a node made a hook there (turns of 90-175 degrees within 20 m, even on the highway). Where a road
    goes on through a node, the stretch within R of it becomes one smooth curve (a quadratic Bezier
    on the road's own tangents) and the node moves onto that curve. The other roads at the node
    then start at the node's new place, leaving the through road's band before they turn away
    (no stretch running along on top of it, no hook)."""
    ends = {}  # node -> [(sid, "a" | "b")]
    for sid, ln in lines.items():
        ends.setdefault(ln["a"], []).append((sid, "a"))
        ends.setdefault(ln["b"], []).append((sid, "b"))
    rank = {"highway": 3, "main": 2, "secondary": 1, "rural": 0, "dirt": -1}
    node_xy = {}
    through_of = {}
    for node, lst in ends.items():
        best = None
        for s1, e1 in lst:
            for s2, e2 in lst:
                if e1 == "b" and e2 == "a" and s1 != s2 and lines[s1]["road"] == lines[s2]["road"]:
                    if best is None or rank[lines[s1]["cat"]] > rank[lines[best[0]]["cat"]]:
                        best = (s1, s2)
        if best is None:
            continue
        s1, s2 = best
        m1, m2 = lines[s1]["m"], lines[s2]["m"]
        L1, L2 = _cum(m1)[-1], _cum(m2)[-1]
        R = min(FAIR_R[lines[s1]["cat"]], 0.4 * L1, 0.4 * L2)
        if R < 24.0:
            continue
        p0 = _point_at(m1, L1 - R)
        p2 = _point_at(m2, R)
        t0 = p0 - _point_at(m1, max(L1 - R - 60.0, 0.0))
        t2 = _point_at(m2, min(R + 60.0, L2)) - p2
        t0 /= max(np.hypot(*t0), 1e-9)
        t2 /= max(np.hypot(*t2), 1e-9)
        # control point: where the two tangents meet (ahead of p0, behind p2), else the chord's middle
        A = np.array([[t0[0], t2[0]], [t0[1], t2[1]]])
        p1 = (p0 + p2) * 0.5
        if abs(np.linalg.det(A)) > 1e-3:
            u, v = np.linalg.solve(A, p2 - p0)
            if 0.0 < u < 2.0 * R and 0.0 < -v < 2.0 * R:
                p1 = p0 + t0 * u
        tt = np.linspace(0.0, 1.0, max(int(2.0 * R / 8.0), 4) + 1)[:, None]
        if float(np.dot(t0, t2)) < -0.3:
            # a hairpin at the node (the road turns back by more than ~110 degrees): a rounded U
            # (cubic, the apex at the node's side), not a chord between the two legs
            bez = _hairpin(p0, p2, t0, t2, m1[-1])
        else:
            bez = (1 - tt) ** 2 * p0 + 2 * (1 - tt) * tt * p1 + tt ** 2 * p2
        mid = len(bez) // 2
        c1, c2 = _cum(m1), _cum(m2)
        lines[s1]["m"] = np.vstack([m1[c1 < L1 - R - 1.0], bez[:mid + 1]])
        lines[s2]["m"] = np.vstack([bez[mid:], m2[c2 > R + 1.0]])
        node_xy[node] = bez[mid]
        through_of[node] = np.vstack([lines[s1]["m"], lines[s2]["m"][1:]])
    # the other roads at a node: start at the node's place, straight out until they leave the
    # through road's band (or 48 m from the node where no road goes through)
    for node, lst in ends.items():
        q = node_xy.get(node)
        thr = through_of.get(node)
        for sid, e in lst:
            ln = lines[sid]
            m = ln["m"] if e == "a" else ln["m"][::-1]
            if q is not None and thr is not None and (np.allclose(m[0], q, atol=0.5)):
                continue  # the through road itself (its new ends are at q)
            start = q if q is not None else m[0]
            c = _cum(m)
            L = c[-1]
            k = 1
            if thr is not None:
                band = {"highway": 40.0, "main": 30.0, "secondary": 26.0, "rural": 24.0, "dirt": 22.0}[lines[sid]["cat"]]
                while k < len(m) - 2 and c[k] < min(0.45 * L, 240.0) and (c[k] < 48.0 or _poly_dist(m[k], thr) < band):
                    k += 1
                if c[k] >= 239.0:
                    # it shares the through road's line for longer (two roads in one band of IMAGE 2):
                    # only the hook at the node goes
                    k = 1
                    while k < len(m) - 2 and c[k] < min(48.0, 0.3 * L):
                        k += 1
            else:
                while k < len(m) - 2 and c[k] < min(48.0, 0.3 * L):
                    k += 1
            nm = np.vstack([start[None, :], m[k:]])
            nm, _ = resample(nm, 8.0)
            ln["m"] = nm if e == "a" else nm[::-1]
    return node_xy


def trace_roads(cost, band):
    H, W = cost.shape
    out = {}
    for rid, name, cat, seq in ROADS:
        pts = []
        idx = {}  # node name -> index in pts
        for i in range(len(seq) - 1):
            a = NODES[seq[i]] if isinstance(seq[i], str) else seq[i]
            b = NODES[seq[i + 1]] if isinstance(seq[i + 1], str) else seq[i + 1]
            im = Image.new("L", (W, H), 0)
            ImageDraw.Draw(im).line([a, b], fill=255, width=1)
            dist = ndi.distance_transform_edt(np.asarray(im) == 0)
            # the hand-placed points say which painted road to follow: it is found near their line
            L = math.hypot(a[0] - b[0], a[1] - b[1])
            corr = dist < (max(16.0, 0.22 * L) if cat == "highway" else max(22.0, 0.3 * L))
            seg = astar(cost, a, b, corr)
            if isinstance(seq[i], str) and seq[i] not in idx:
                idx[seq[i]] = len(pts) if not pts else len(pts) - 1
            pts += seg if not pts else seg[1:]
        idx[seq[-1]] = len(pts) - 1
        # loops are cut between nodes only, so the node indices stay valid
        names = [s for s in seq if isinstance(s, str)]
        clean = []
        node_at = {}
        for k in range(len(names) - 1):
            part = remove_loops(pts[idx[names[k]]: idx[names[k + 1]] + 1])
            if not clean:
                node_at[names[k]] = 0
                clean += part
            else:
                clean += part[1:]
            node_at[names[k + 1]] = len(clean) - 1
        out[rid] = {"name": name, "category": cat, "px": clean, "node_at": node_at}
    return out


def trace_links(cost, roads, lakes):
    """The LINKS: a free path search from end to end. Cells near the traced roads cost much more
    (fading out 16 px from them; not near the two ends), so a link never runs on or beside another
    road, only crosses one where it must (the crossing becomes a junction). The map's border
    (14 px) is avoided the same way, and the lakes are closed."""
    H, W = cost.shape
    rm = np.zeros((H, W), bool)
    for r in roads.values():
        for x, y in r["px"]:
            rm[int(y), int(x)] = True
    dr = ndi.distance_transform_edt(~rm)
    yy, xx = np.ogrid[:H, :W]
    border = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy))
    pen = 120.0 * np.clip((16.0 - dr) / 10.0, 0.0, 1.0) + np.where(border < 14, 200.0, 0.0)
    out = {}
    for rid, na, nb, cat in LINKS:
        a, b = NODES[na], NODES[nb]
        ends = (((xx - a[0]) ** 2 + (yy - a[1]) ** 2) < 6 ** 2) | (((xx - b[0]) ** 2 + (yy - b[1]) ** 2) < 6 ** 2)
        c = (cost + np.where(ends, 0.0, pen)).astype(np.float32)
        c[lakes] = 1e4
        px = remove_loops(astar(c, a, b, np.ones((H, W), bool)))
        out[rid] = {"name": "", "category": cat, "px": px, "node_at": {na: 0, nb: len(px) - 1}}
    return out

# ------------------------------------------------------------------ heights
def node_heights(roads):
    """Wanted heights, then relaxed until every stretch between two nodes is within its grade."""
    h = {k: float(v) for k, v in NODE_H.items()}
    edges = []
    for rid, r in roads.items():
        px = r["px"]
        items = sorted(r["node_at"].items(), key=lambda kv: kv[1])
        for (na, ia), (nb, ib) in zip(items, items[1:]):
            L = sum(math.hypot(px[k + 1][0] - px[k][0], px[k + 1][1] - px[k][1]) for k in range(ia, ib)) * M_PER_PX
            edges.append((na, nb, L * 0.92 * GRADE[r["category"]]))  # 8 % margin for the smoothing
    for _ in range(200):
        moved = 0.0
        for a, b, lim in edges:
            d = h[b] - h[a]
            if abs(d) > lim:
                ex = (abs(d) - lim) * 0.5
                s = 1.0 if d > 0 else -1.0
                h[b] -= s * ex
                h[a] += s * ex
                moved += ex
        if moved < 0.01:
            break
    return h, edges


def road_profiles(roads, nh):
    """Height along each road: linear in distance between its nodes, smoothed (grade kept)."""
    for r in roads.values():
        a = np.array(r["px"], np.float64)
        d = np.r_[0.0, np.cumsum(np.hypot(*np.diff(a, axis=0).T))] * M_PER_PX
        items = sorted(r["node_at"].items(), key=lambda kv: kv[1])
        xs = [d[i] for _, i in items]
        ys = [nh[n] for n, _ in items]
        r["h"] = np.interp(d, xs, ys)
        r["d"] = d


def build_heights(im1, valley, roads, lakes, rivers):
    H, W = valley.shape
    cell = M_PER_PX
    # road heights on a raster (the height of the nearest road pixel)
    rh = np.full((H, W), np.nan)
    for r in roads.values():
        for (x, y), hh in zip(r["px"], r["h"]):
            rh[int(y), int(x)] = hh
    has = ~np.isnan(rh)
    dist_road, (iy, ix) = ndi.distance_transform_edt(~has, return_indices=True)
    near_h = rh[iy, ix]
    # valley floor: IMAGE 2's grey area (and the lakes); its height spreads from the roads: next to
    # a road its own height, further away a broad smooth surface (no hard edges between roads)
    # far from the roads: a weighted mean of the road heights around (normalised convolution: no
    # Voronoi edges between roads of different heights)
    hv = np.where(has, rh, 0.0)
    # far from every road (the map's rim) the floor tends to the mean road height
    mean_h = float(rh[has].mean())
    eps = 2e-4
    floor_s = (ndi.gaussian_filter(hv, 35.0) + eps * mean_h) / (ndi.gaussian_filter(has.astype(float), 35.0) + eps)
    near_w = (ndi.gaussian_filter(hv, 8.0) + eps * floor_s) / (ndi.gaussian_filter(has.astype(float), 8.0) + eps)
    t = np.clip(dist_road / 25.0, 0.0, 1.0)
    floor_s = near_w * (1 - t) + floor_s * t
    floor_l = ndi.gaussian_filter(near_h, 2.0)
    w_road = np.exp(-(dist_road / 7.0) ** 2)
    floor = w_road * floor_l + (1 - w_road) * floor_s
    floor = np.where(dist_road < 1.5, near_h, floor)
    # the valley mask without the specks of the painted image (they would dig pits in the mountains)
    valley = ndi.binary_closing(valley, iterations=2)
    lab, n = ndi.label(valley)
    sizes = ndi.sum(valley, lab, range(1, n + 1))
    valley = np.isin(lab, 1 + np.nonzero(sizes >= 150)[0])
    holes = ndi.binary_fill_holes(valley) & ~valley
    hl, hn = ndi.label(holes)
    hs = ndi.sum(holes, hl, range(1, hn + 1))
    valley |= np.isin(hl, 1 + np.nonzero(hs < 60)[0])
    # every road runs in a valley floor of its own, 2 px (64 m) each side: a road that leaves IMAGE 2's
    # grey valleys (a link over a saddle) would otherwise have the full mountain relief rising right
    # beside it, a wall over the road (the player's picture, 8 Dec 2026, at N_END4)
    vmask = valley | lakes | ndi.binary_dilation(has, iterations=2)
    # mountains: rise with the distance from the valley floor; higher where IMAGE 1 shows snow / rock
    R, G, B = im1[..., 0], im1[..., 1], im1[..., 2]
    lum = (R + G + B) / 3
    sat = (im1.max(-1) - im1.min(-1)) / (im1.max(-1) + 1)
    snow = ((lum > 185) & (sat < 0.2)).astype(np.float32)
    rock = ((lum > 70) & (lum <= 185) & (sat < 0.32) & ~(G > R + 12)).astype(np.float32)
    high = np.clip(ndi.gaussian_filter(snow * 1.0 + rock * 0.55, 14.0) * 1.6, 0.0, 1.0)
    if PEAK_HIGH is not None:  # the picture's peaks (hand-placed): their rock and snow share
        high = np.maximum(high, PEAK_HIGH)
    d_val = ndi.distance_transform_edt(~vmask) * cell  # m from the valley floor
    amp = 320.0 + 1900.0 * high  # relief above the floor (m): forested hills, high peaks
    relief = amp * (1.0 - np.exp(-d_val / 1100.0)) + 0.06 * d_val * np.exp(-d_val / 2500.0) * 0.0
    # gentle valley sides: a valley floor rises a little to its edge
    rise = np.where(vmask, np.minimum(ndi.distance_transform_edt(vmask), 30.0), 0.0)
    land = floor + relief
    # the floor of wide valleys is flat near its road, rising a few metres towards the slopes
    edge_d = ndi.distance_transform_edt(vmask) * cell
    land = np.where(vmask, floor + 0.03 * np.minimum(dist_road * cell, 400.0), land)
    land = ndi.gaussian_filter(land, 0.8)
    # report: road pixels with ground much higher than the road within 64 m (a wall over the road)
    walls = {}
    mx = ndi.maximum_filter(land, size=5)
    for rid, r in roads.items():
        n = sum(1 for (x, y), hh in zip(r["px"], r["h"]) if mx[int(y), int(x)] - hh > 80.0)
        if n:
            walls[rid] = n
    print("road pixels with ground > 80 m above the road within 64 m:", walls)
    on = {}
    for rid, r in roads.items():
        n = sum(1 for (x, y), hh in zip(r["px"], r["h"]) if land[int(y), int(x)] - hh > 20.0)
        if n:
            on[rid] = n
    print("road pixels with ground > 20 m above the road on the road itself:", on)
    return land, high, snow, rock, dist_road * cell, floor
# ------------------------------------------------------------------ water
def water_masks(im1, valley):
    R, G, B = im1[..., 0], im1[..., 1], im1[..., 2]
    blue = (B > 150) & (B - R > 90) & (G > 75) & (G < 165) & (R < 95)
    lab, n = ndi.label(blue)
    sizes = ndi.sum(blue, lab, range(1, n + 1))
    lakes = np.zeros_like(blue)
    rivers = np.zeros_like(blue)
    for k, s in enumerate(sizes, 1):
        comp = lab == k
        if s < 6:
            continue
        # a lake is a fat blob (its opening survives), a river a thin line
        if s > 120 and ndi.binary_opening(comp, iterations=2).sum() > 0.35 * s:
            lakes |= ndi.binary_opening(comp, iterations=1)
        else:
            rivers |= comp
    rivers &= valley | ndi.binary_dilation(valley, iterations=2)
    return lakes, rivers


def shore_roads(lakes, rivers, roads):
    """Where a road of IMAGE 2 runs along a lake shore or a river (IMAGE 1 draws the water under the
    road's line), the road's own pixels and the ones beside them are land: an embankment, not water
    to bridge for hundreds of metres. Short overlaps (a road crossing a river) stay: bridges."""
    rr = np.zeros_like(lakes)
    for r in roads.values():
        for x, y in r["px"]:
            rr[int(y), int(x)] = True
    band = ndi.binary_dilation(rr, structure=np.ones((3, 3), bool))
    wet = (lakes | rivers) & band
    lab, n = ndi.label(wet, structure=np.ones((3, 3), bool))
    drop = np.zeros_like(lakes)
    cleared = 0
    for k in range(1, n + 1):
        comp = lab == k
        # road pixels along this overlap: a crossing touches a few, a shore road runs along many
        if (rr & ndi.binary_dilation(comp, structure=np.ones((3, 3), bool))).sum() > 5:
            drop |= comp
            cleared += 1
    # junctions stand on dry ground (no junction on a bridge): no water within 3 px of a node
    yy, xx = np.ogrid[:lakes.shape[0], :lakes.shape[1]]
    for nx, ny in NODES.values():
        drop |= ((xx - nx) ** 2 + (yy - ny) ** 2 <= 9) & (lakes | rivers)
    print("shore roads: %d stretches of water under a road made land (%d px with the nodes' ground)" % (cleared, drop.sum()))
    return lakes & ~drop, rivers & ~drop


def lake_list(lakes, floor):
    lab, n = ndi.label(ndi.binary_dilation(lakes, iterations=3))
    lab = lab * lakes
    out = []
    for k in range(1, n + 1):
        comp = lab == k
        ring = ndi.binary_dilation(comp, iterations=3) & ~comp
        lvl = float(np.percentile(floor[ring], 10)) - 1.0
        ys, xs = np.nonzero(comp)
        out.append({"id": k, "level_m": lvl, "area_km2": comp.sum() * M_PER_PX ** 2 / 1e6,
                    "centre_px": [float(xs.mean()), float(ys.mean())], "mask": comp})
    return out
def rle_rows(lc):
    rows = []
    for row in lc:
        s = []
        cur = row[0]
        n = 0
        for v in row:
            if v == cur:
                n += 1
            else:
                s.append("%d%s" % (n, chr(97 + int(cur))))
                cur = v
                n = 1
        s.append("%d%s" % (n, chr(97 + int(cur))))
        rows.append("".join(s))
    return rows


# ------------------------------------------------------------------ output helpers
def grid(arr, typ, scale, about):
    q = np.round(arr / scale)
    if typ == "int8":
        q = np.clip(q, -128, 127).astype(np.int8)
    elif typ == "uint8":
        q = np.clip(q, 0, 255).astype(np.uint8)
    else:
        q = np.clip(q, -32768, 32767).astype("<i2")
    raw = q.tobytes()
    return {"w": int(arr.shape[1]), "h": int(arr.shape[0]), "cell_m": M_PER_PX, "type": typ, "scale": scale,
            "bytes": len(raw), "about": about, "gzip_b64": base64.b64encode(gzip.compress(raw, 9)).decode()}


# ------------------------------------------------------------------ the picture
def load_picture(src):
    """The picture as a top view (RECT px), the mask of everything painted over the land (title,
    legend, scale, north arrow, labels, symbols) and the road masks."""
    orig = Image.open(os.path.join(src, SRC_NAME)).convert("RGB")
    assert orig.size == (SRC_W, SRC_H), orig.size
    top = orig.resize((W_PX, H_PX), Image.BICUBIC)
    im = np.asarray(top).astype(np.float32)
    H, W = H_PX, W_PX
    over = np.zeros((H, W), bool)

    def box(x0, y0, x1, y1, pad=0):
        a = rp((x0 - pad, y0 - pad))
        b = rp((x1 + pad, y1 + pad))
        over[max(int(a[1]), 0):min(int(b[1]) + 1, H), max(int(a[0]), 0):min(int(b[0]) + 1, W)] = True

    for b in OVERLAYS + LABEL_BOXES + CLOUDS:
        box(*b, pad=3)
    for p in FUEL + [g[1] for g in GARAGES]:
        box(p[0] - 15, p[1] - 15, p[0] + 15, p[1] + 15)
    for _n, p, _r in CONSTRUCTION:
        box(p[0] - 24, p[1] - 22, p[0] + 24, p[1] + 20)
    R, G, B = im[..., 0], im[..., 1], im[..., 2]
    lum = (R + G + B) / 3
    mx = im.max(-1)
    sat = (mx - im.min(-1)) / (mx + 1)
    # roads: the highways' dark grey bands and the lighter road lines (brighter than the land
    # around them, unsaturated), not in the textured rock of the peaks
    th = lum - ndi.grey_opening(lum, size=(9, 9))
    lines = (sat < 0.28) & (lum > 85) & (th > 12)
    m = ndi.uniform_filter(lum, 3)
    var = ndi.uniform_filter(lum * lum, 3) - m * m
    hw = (sat < 0.16) & (lum > 70) & (lum < 200) & (var < 250)
    lowsat = ndi.uniform_filter(((sat < 0.25) & (lum > 60)).astype(np.float32), 25)
    lines &= lowsat < 0.55
    hw &= lowsat < 0.6
    # the highways' wide grey bands, found on the original picture (they are 5-9 px wide there)
    o = np.asarray(orig).astype(np.float32)
    olum = o.mean(-1)
    omx = o.max(-1)
    osat = (omx - o.min(-1)) / (omx + 1)
    grey = ndi.binary_closing((osat < 0.16) & (olum > 80) & (olum < 235), structure=np.ones((3, 3)))
    wide = ndi.binary_opening(grey, structure=np.ones((5, 5)))
    wide &= ndi.uniform_filter(((osat < 0.25) & (olum > 60)).astype(np.float32), 31) < 0.5
    global WIDE_ORIG
    WIDE_ORIG = ndi.binary_dilation(wide, iterations=3)
    wide = np.asarray(Image.fromarray((wide * 255).astype(np.uint8)).resize((W_PX, H_PX), Image.NEAREST)) > 0
    hw |= wide
    # (21 Dec 2026) the second picture's asphalt: grey and unsaturated, in thin bands (not the large
    # grey blobs of rock, snow, roofs); its centre lines are where the hand-placed junctions snap to
    grey2 = (osat < 0.18) & (olum > 70) & (olum < 235)
    dens = ndi.uniform_filter(grey2.astype(np.float32), 21)
    asph = ndi.binary_closing(grey2 & (dens < 0.55), structure=np.ones((3, 3)))
    lab, n = ndi.label(asph)
    if n:
        sizes = ndi.sum(asph, lab, range(1, n + 1))
        asph = np.isin(lab, 1 + np.nonzero(sizes > 120)[0])
    for x0, y0, x1, y1 in OVERLAYS + LABEL_BOXES:
        asph[max(y0 - 3, 0):y1 + 3, max(x0 - 3, 0):x1 + 3] = False
    global ASPHALT_ORIG
    ASPHALT_ORIG = asph
    lines |= np.asarray(Image.fromarray((asph * 255).astype(np.uint8)).resize((W_PX, H_PX), Image.NEAREST)) > 0
    return orig, top, im, over, lines, hw


def classify(im, over, roads_paint):
    """Land classes of the picture, with everything painted over the land (and the roads) taken
    from the land around it."""
    hide = over | roads_paint
    _, (iy, ix) = ndi.distance_transform_edt(hide, return_indices=True)
    clean = im[iy, ix]
    clean = ndi.median_filter(clean, size=(3, 3, 1))
    R, G, B = clean[..., 0], clean[..., 1], clean[..., 2]
    lum = (R + G + B) / 3
    mx = clean.max(-1)
    sat = (mx - clean.min(-1)) / (mx + 1)
    water = (B > G - 5) & (B > R + 30) & (G > R + 10) & (lum > 35)
    zone = np.zeros(water.shape, bool)
    for x0, y0, x1, y1 in WATER_ZONES:
        a, b = rp((x0, y0)), rp((x1, y1))
        zone[int(a[1]):int(b[1]) + 1, int(a[0]):int(b[0]) + 1] = True
    water &= zone
    lab, n = ndi.label(water)
    if n:
        sizes = ndi.sum(water, lab, range(1, n + 1))
        water = np.isin(lab, 1 + np.nonzero(sizes >= 25)[0])
    white_water = (lum > 150) & (sat < 0.2) & ndi.binary_dilation(water, iterations=3) & zone
    water = ndi.binary_closing(water | white_water, iterations=2) & zone
    green = (G > R + 6) & (G > B + 4)
    snow = (lum > 185) & (sat < 0.18) & ~water
    rock = (~green) & (sat < 0.3) & (lum > 60) & (lum <= 185) & ~water
    dark = (lum < 60) & ~water
    forest = green & (lum < 92) | (dark & (G >= R))
    meadow = green & (lum >= 92)
    fields = (R > 150) & (G > 130) & (B < 110) & (R - B > 60) & (np.abs(R - G) < 45) & ~green
    sand = (R > 120) & (G > 95) & (B > 60) & (R - B > 25) & (R - B < 75) & (sat < 0.38) & (sat > 0.12) & ~green & ~fields
    return clean, {"water": water, "snow": snow, "rock": rock, "forest": forest, "meadow": meadow, "fields": fields, "sand": sand}


CLASSES = ["sea", "lake_river", "snow", "urban", "rock", "beach", "mountain", "forest", "grassland", "fields", "no_data"]
PEAK_HIGH = None
WATER_ZONE = None  # top-view mask of the owner's water outlines
WATER_FILLED = None  # the outlines themselves, filled (no margin)
BRIDGE_ZONE = None  # top-view mask of the owner's yellow bridge / flyover zones


def to_top(mask_orig):
    """An original-picture mask as a top-view mask."""
    return np.asarray(Image.fromarray((mask_orig * 255).astype(np.uint8)).resize((W_PX, H_PX), Image.NEAREST)) > 0


def peak_high():
    """The share of rock and snow around the picture's peaks: 1 at the summit, fading out."""
    yy, xx = np.ogrid[:H_PX, :W_PX]
    out = np.zeros((H_PX, W_PX), np.float32)
    for x, y, r, k in PEAKS:
        c = rp((x, y))
        rx = r * W_PX / SRC_W
        d2 = ((xx - c[0]) / rx) ** 2 + ((yy - c[1]) / (rx * 0.9)) ** 2
        out = np.maximum(out, (k * np.exp(-1.6 * d2)).astype(np.float32))
    return out


def straighten_tunnels(roads):
    """Inside a tunnel the road runs straight from portal to portal (the path search would follow
    the picture's surface)."""
    for road, _name, a, b in TUNNELS:
        r = roads[road]
        px = r["px"]
        ia = int(np.argmin([math.hypot(p[0] - a[0], p[1] - a[1]) for p in px]))
        ib = int(np.argmin([math.hypot(p[0] - b[0], p[1] - b[1]) for p in px]))
        lo, hi = min(ia, ib), max(ia, ib)
        n = hi - lo
        if n < 2:
            continue
        p0, p1 = np.array(px[lo], float), np.array(px[hi], float)
        steps = max(int(np.hypot(*(p1 - p0))), 2)
        line = [tuple(p0 + (p1 - p0) * t) for t in np.linspace(0.0, 1.0, steps + 1)]
        r["px"] = px[:lo] + line + px[hi + 1:]
        shift = len(line) - (n + 1)
        r["node_at"] = {k: (v if v <= lo else v + shift) for k, v in r["node_at"].items()}


def main():
    global PEAK_HIGH
    src, out_dir, docs = sys.argv[1], sys.argv[2], sys.argv[3]
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(docs, exist_ok=True)
    orig, top, im, over, lines, hw = load_picture(src)
    H, W = H_PX, W_PX
    # the hand-traced network; the heights wanted at its junctions from the land (the picture's
    # peaks: rock and snow around)
    hv = np.asarray(Image.fromarray((peak_high() * 255).astype(np.uint8)).resize((SRC_W, SRC_H), Image.BILINEAR)).astype(np.float32) / 255.0
    load_network(np.clip(ndi.gaussian_filter(hv, 45.0) * 2.5, 0.0, 1.0))
    yy, xx = np.ogrid[:H, :W]
    # construction zones (their flat earth) and towns, as masks
    cz = np.zeros((H, W), bool)
    for _n, p, r in CONSTRUCTION:
        c = rp(p)
        rx, rz = 0.4 * r * W / SRC_W, 0.4 * r * 0.62 * H / SRC_H
        cz |= ((xx - c[0]) / rx) ** 2 + ((yy - c[1]) / rz) ** 2 < 1.0
    town = np.zeros((H, W), bool)
    for _id, _name, p in TOWNS:
        c = rp(p)
        town |= ((xx - c[0]) / 42.0) ** 2 + ((yy - c[1]) / 34.0) ** 2 < 1.0
    roads_paint = ndi.binary_dilation(lines | hw, iterations=1)
    clean, cls = classify(im, over, roads_paint)
    # the path search's cost: the painted roads cheap, meadows and fields fair, forest dearer,
    # rock and snow dear, water very dear
    cost = np.full((H, W), 16.0, np.float32)
    cost[cls["forest"]] = 24.0
    cost[cls["rock"] | cls["snow"]] = 48.0
    cost[cls["water"]] = 400.0
    near = ndi.binary_dilation(lines | hw, iterations=1)
    cost[near] = 4.0
    cost[lines] = 1.5
    cost[hw] = 1.0
    cost[over] = np.minimum(cost[over], 10.0)
    roads = trace_roads(cost, lines | hw)
    straighten_tunnels(roads)
    # the land classes again, with the traced roads painted out (their grey is not rock)
    traced = np.zeros((H, W), bool)
    traced_hw = np.zeros((H, W), bool)
    for rid, r in roads.items():
        cat = next(c for i, _n, c, _s in ROADS if i == rid)
        for x, y in r["px"]:
            (traced_hw if cat == "highway" else traced)[int(y), int(x)] = True
    clean, cls = classify(im, over, roads_paint | ndi.binary_dilation(hw, iterations=2) | ndi.binary_dilation(traced, iterations=4)
                          | ndi.binary_dilation(traced_hw, iterations=8))
    big_over = np.zeros((H, W), bool)  # the title, legend, scale bar, north arrow and clouds
    for x0, y0, x1, y1 in OVERLAYS + CLOUDS:
        a, b = rp((x0 - 3, y0 - 3)), rp((x1 + 3, y1 + 3))
        big_over[max(int(a[1]), 0):int(b[1]) + 1, max(int(a[0]), 0):int(b[0]) + 1] = True
    PEAK_HIGH = peak_high()
    nh, edges = node_heights(roads)
    road_profiles(roads, nh)
    # water: the lakes (large blobs) and the rivers (lines)
    wat = cls["water"]
    lab, n = ndi.label(wat)
    sizes = ndi.sum(wat, lab, range(1, n + 1)) if n else []
    lakes = np.zeros((H, W), bool)
    rivers = np.zeros((H, W), bool)
    for k, s in enumerate(sizes, 1):
        comp = lab == k
        if s > 600 and ndi.binary_opening(comp, iterations=4).sum() > 0.4 * s:
            lakes |= ndi.binary_opening(comp, iterations=2)
            rivers |= comp & ~ndi.binary_dilation(ndi.binary_opening(comp, iterations=4), iterations=3)
        else:
            rivers |= comp
    rivers = ndi.binary_opening(rivers | ndi.binary_closing(rivers, iterations=2), iterations=0) if False else rivers
    lakes, rivers = shore_roads(lakes, rivers, roads)
    # the valley floors: meadows, fields, towns, construction zones, water and the woods near them;
    # the large forests of the map's rim and the peaks rise from them
    low = cls["meadow"] | cls["fields"] | town | cz | lakes | rivers
    low = ndi.binary_opening(low, iterations=1)
    valley = ndi.binary_dilation(low, iterations=10) & ~ndi.binary_erosion(cls["rock"] | cls["snow"], iterations=2)
    hi_img = np.zeros_like(clean)
    hi_img[...] = clean
    land, high, snow, rock, road_dist, floor = build_heights(hi_img, valley, roads, lakes, rivers)
    lks = lake_list(lakes, floor)
    water_level = floor - 2.0
    for L in lks:
        water_level[L["mask"]] = L["level_m"]
    # the rivers near a lake (its inflow and outflow, its painted fringes): at the lake's level, one
    # flat water surface where they meet (no step in the water under a bridge)
    for L in lks:
        near_l = (ndi.distance_transform_edt(~L["mask"]) < 18) & rivers & ~lakes
        water_level[near_l] = L["level_m"]
    wmask = lakes | rivers
    _dw, (iy, ix) = ndi.distance_transform_edt(~wmask, return_indices=True)
    water_level = water_level[iy, ix]
    river_c = rivers & ~lakes
    d_lake = ndi.distance_transform_edt(~lakes) * M_PER_PX - ndi.distance_transform_edt(lakes) * M_PER_PX
    d_riv = ndi.distance_transform_edt(~river_c) * M_PER_PX - 14.0
    sdf = np.minimum(d_lake, d_riv)
    bank = np.maximum(land, water_level + 0.5 + 0.02 * np.maximum(sdf, 0))
    tb = np.clip((sdf - 120.0) / 260.0, 0.0, 1.0)
    land = np.where(sdf < 0, water_level - 3.0, bank * (1 - tb) + land * tb)
    # tunnel ridges: rock cover over the tunnels
    ridges = []
    for road, name, a, b in TUNNELS:
        ma, mb = px_to_m(a), px_to_m(b)
        r = roads[road]
        ia = int(np.argmin([math.hypot(p[0] - a[0], p[1] - a[1]) for p in r["px"]]))
        ib = int(np.argmin([math.hypot(p[0] - b[0], p[1] - b[1]) for p in r["px"]]))
        top_h = float(max(r["h"][ia], r["h"][ib]) + 110.0)
        ridges.append({"road": road, "name": name, "top_m": top_h, "portals": [list(ma), list(mb)]})
        seg = np.array(r["px"][min(ia, ib):max(ia, ib) + 1], np.float64)
        msk = np.zeros((H, W), bool)
        inner = seg[2:-2] if len(seg) > 5 else seg[len(seg) // 2:len(seg) // 2 + 1]
        for x, y in inner:
            msk[int(y), int(x)] = True
        dd = ndi.distance_transform_edt(~msk) * M_PER_PX
        bump = top_h * np.exp(-(dd / 260.0) ** 2)
        land = np.maximum(land, np.where(dd < 900, bump, -1e9))
    # ---------------------------------------------------------------- segments in metres
    node_ids = {}
    nodes_out = []
    for name in NODES:
        node_ids[name] = len(nodes_out)
        x, z = px_to_m(NODES[name])
        nodes_out.append({"id": len(nodes_out), "name": name, "x": round(x, 1), "z": round(z, 1), "h": round(nh[name], 1), "degree": 0})
    segments = []
    roads_out = []
    km = {"highway": 0.0, "main": 0.0, "secondary": 0.0, "rural": 0.0, "dirt": 0.0}
    tunnels_out = []
    lines_m = {}
    order = {}
    for rid, name, cat, seq in ROADS:
        r = roads[rid]
        px = r["px"]
        items = sorted(r["node_at"].items(), key=lambda kv: kv[1])
        for q, ((na, ia), (nb, ib)) in enumerate(zip(items, items[1:])):
            part = smooth_px(px[ia:ib + 1], 3)
            part[0] = NODES[na]
            part[-1] = NODES[nb]
            m = part * M_PER_PX
            m, _ = resample(m, 8.0)
            m = unzig(m)
            lines_m["%s-%d" % (rid, q + 1)] = {"road": rid, "cat": cat, "a": na, "b": nb, "m": m}
            order.setdefault(rid, []).append("%s-%d" % (rid, q + 1))
    node_xy = fair_nodes(lines_m)
    separate_roads(lines_m, node_xy)
    relocate_tips(lines_m, node_xy)
    untangle(lines_m)
    for ln in lines_m.values():
        ln["m"] = unzig(ln["m"])
    for name, (xy, h) in detach_parallel(order, lines_m, node_xy, roads).items():
        node_ids[name] = len(nodes_out)
        nodes_out.append({"id": len(nodes_out), "name": name, "x": round(float(xy[0]), 1), "z": round(float(xy[1]), 1), "h": round(h, 1), "degree": 0})
    # (21 Dec 2026) again after the detaching: a road moved to its own junction can cross the
    # road it left just after it (touching there instead)
    untangle(lines_m)
    for name, (xy, h) in cross_cut(order, lines_m, node_xy, roads).items():
        node_ids[name] = len(nodes_out)
        nodes_out.append({"id": len(nodes_out), "name": name, "x": round(float(xy[0]), 1), "z": round(float(xy[1]), 1), "h": round(h, 1), "degree": 0})
    for name, (xy, h) in split_crossings(order, lines_m, node_xy, roads).items():
        node_ids[name] = len(nodes_out)
        nodes_out.append({"id": len(nodes_out), "name": name, "x": round(float(xy[0]), 1), "z": round(float(xy[1]), 1), "h": round(h, 1), "degree": 0})
    folds = 0
    for ln in lines_m.values():
        n0 = len(ln["m"])
        ln["m"] = defold(ln["m"])
        folds += int(len(ln["m"]) != n0)
        # (21 Dec 2026) every bend rounded over ~50 m (the guide points and the picture's pixels
        # left kinks a road's edge would fold at); ends kept, so the junctions stay where they are
        m = ln["m"]
        for _ in range(8):
            if len(m) < 5:
                break
            b = m.copy()
            b[1:-1] = 0.25 * m[:-2] + 0.5 * m[1:-1] + 0.25 * m[2:]
            m = b
        ln["m"], _ = resample(m, 8.0)
    print("folds taken out: %d lines" % folds)
    for name in NODES:
        if name in node_xy:
            nodes_out[node_ids[name]]["x"] = round(float(node_xy[name][0]), 1)
            nodes_out[node_ids[name]]["z"] = round(float(node_xy[name][1]), 1)
    for rid, name, cat, seq in ROADS:
        total = 0.0
        for q, key in enumerate(order[rid]):
            na, nb = lines_m[key]["a"], lines_m[key]["b"]
            m = rdp(lines_m[key]["m"], 0.6)
            L = float(np.sum(np.hypot(*np.diff(m, axis=0).T)))
            total += L
            sid = "%s-%d" % (rid, q + 1)
            tl = []
            for troad, tname, a, b in TUNNELS:
                if troad != rid:
                    continue
                ma, mb = np.array(px_to_m(a)), np.array(px_to_m(b))
                dd = np.r_[0.0, np.cumsum(np.hypot(*np.diff(m, axis=0).T))]
                da = dd[int(np.argmin(np.hypot(*(m - ma).T)))]
                db = dd[int(np.argmin(np.hypot(*(m - mb).T)))]
                # both portals on this stretch (a stretch next to a tunnel is not in it)
                if max(np.min(np.hypot(*(m - ma).T)), np.min(np.hypot(*(m - mb).T))) < 260 and abs(db - da) > 50:
                    tl.append({"from_m": round(float(min(da, db)), 1), "to_m": round(float(max(da, db)), 1), "name": tname})
                    tunnels_out.append({"segment": sid, "name": tname, "length_m": round(float(abs(db - da)), 1)})
            spec = {"highway": (100, 80, 2), "main": (80, 70, 1), "secondary": (60, 50, 1), "rural": (40, 40, 1), "dirt": (40, 30, 1)}[cat]
            segments.append({"id": sid, "road": rid, "category": cat, "a": node_ids[na], "b": node_ids[nb],
                             "length_m": round(L, 1), "speed_kmh": spec[0], "truck_speed_kmh": spec[1],
                             "lanes_per_direction": spec[2], "direction": "both", "connects": [node_ids[na], node_ids[nb]],
                             "bridges_m": [], "tunnels": tl, "points": [[round(float(x), 1), round(float(y), 1)] for x, y in m]})
            nodes_out[node_ids[na]]["degree"] += 1
            nodes_out[node_ids[nb]]["degree"] += 1
        km[cat] += total / 1000.0
        roads_out.append({"id": rid, "name": name, "category": cat, "length_m": round(total, 1)})
    used = {n for s in segments for n in (s["a"], s["b"])}

    def nearest_road(x, z, cats=None):
        bd, bp = 1e18, None
        for s in segments:
            if cats and s["category"] not in cats:
                continue
            pts = np.array(s["points"])
            d = np.hypot(pts[:, 0] - x, pts[:, 1] - z)
            k = int(np.argmin(d))
            if d[k] < bd:
                bd = float(d[k])
                kk = min(max(k, 1), len(pts) - 1)
                bp = (s["id"], [float(pts[k][0]), float(pts[k][1])], [float(pts[kk][0] - pts[kk - 1][0]), float(pts[kk][1] - pts[kk - 1][1])])
        return bd, bp

    # ---------------------------------------------------------------- places and sites
    places_out = []
    for pid, name, p in TOWNS:
        x, z = px_to_m(rp(p))
        best = min(used, key=lambda i: (nodes_out[i]["x"] - x) ** 2 + (nodes_out[i]["z"] - z) ** 2)
        bd, bp = nearest_road(x, z)
        places_out.append({"id": pid, "name": name, "region": "alpes", "kind": "city", "cargo": [], "image_px": list(p),
                           "x": round(x, 1), "z": round(z, 1), "node": best,
                           "node_distance_m": round(math.hypot(nodes_out[best]["x"] - x, nodes_out[best]["z"] - z), 1),
                           "road_segment": bp[0], "road_point": [round(bp[1][0], 1), round(bp[1][1], 1)], "road_distance_m": round(bd, 1)})
    sites = []

    def site(sid, kind, name, p, radius=0.0):
        """A symbol of the picture: fuel stations and garages stand beside the nearest road (on the
        symbol's side), the construction zones where the picture paints them."""
        x, z = px_to_m(rp(p))
        bd, bp = nearest_road(x, z, ["highway", "main", "secondary"] if kind != "construction" else None)
        d = np.array(bp[2])
        d /= max(np.hypot(*d), 1e-9)
        if kind != "construction":
            q = np.array(bp[1])
            nrm = np.array([-d[1], d[0]])
            side = 1.0 if float(np.dot(np.array([x, z]) - q, nrm)) >= 0.0 else -1.0
            off = {"fuel": 42.0, "garage": 95.0}[kind]
            x, z = (q + nrm * side * off).tolist()
        sites.append({"id": sid, "kind": kind, "name": name, "image_px": list(p), "x": round(x, 1), "z": round(z, 1),
                      "road_segment": bp[0], "road_point": [round(bp[1][0], 1), round(bp[1][1], 1)],
                      "road_dir": [round(float(d[0]), 4), round(float(d[1]), 4)], "road_distance_m": round(bd, 1),
                      "radius_m": round(radius, 1)})

    def reach(p):
        x, z = px_to_m(rp(p))
        return nearest_road(x, z, ["highway", "main", "secondary"])[0]

    dropped = []
    for k, p in enumerate(FUEL):
        if reach(p) > SITE_MAX_ROAD_M:
            dropped.append("fuel_%02d" % (k + 1))
            continue
        site("fuel_%02d" % (k + 1), "fuel", "Gasolinera", p)
    for gid, p in GARAGES:
        if reach(p) > SITE_MAX_ROAD_M:
            dropped.append("garage_" + gid)
            continue
        site("garage_" + gid, "garage", "Taller", p)
    print("symbols with no road of the drawing within %.0f m (left out): %s" % (SITE_MAX_ROAD_M, dropped))
    for cid, p, r in CONSTRUCTION:
        site(cid, "construction", "Zona de construcción", p, r * MAP_W_M / SRC_W * 0.4)
        x, z = px_to_m(rp(p))
        places_out.append({"id": cid, "name": "Zona de construcción", "region": "alpes", "kind": "construction", "cargo": [],
                           "image_px": list(p), "x": round(x, 1), "z": round(z, 1), "radius_m": round(r * MAP_W_M / SRC_W * 0.4, 1),
                           "node": -1, "node_distance_m": 0.0, "road_segment": sites[-1]["road_segment"],
                           "road_point": sites[-1]["road_point"], "road_distance_m": sites[-1]["road_distance_m"]})
    labels_out = [{"name": n, "kind": k, "x": round(px_to_m(rp(p))[0], 1), "z": round(px_to_m(rp(p))[1], 1), "image_px": list(p)} for n, k, p in LABELS]
    # ---------------------------------------------------------------- dams (the road runs on the crest)
    dams = []
    for dname, p, length_m in DAMS:
        c = np.array(px_to_m(rp(p)))
        bd, bp = nearest_road(c[0], c[1])
        rpnt = np.array(bp[1])
        rd = np.array(bp[2])
        rd /= max(np.hypot(*rd), 1e-9)
        # the road's height there (the traced profile of its road)
        seg = next(s for s in segments if s["id"] == bp[0])
        rroad = roads[seg["road"]]
        rpx = np.array(rroad["px"], np.float64) * M_PER_PX
        hroad = float(rroad["h"][int(np.argmin(np.hypot(*(rpx - rpnt).T)))])
        # the valley below (downstream, south): the river's floor
        gx, gz = int(rpnt[0] / M_PER_PX), int(rpnt[1] / M_PER_PX)
        foot = float(np.min(land[gz + 2:gz + 10, gx - 3:gx + 4]))
        up = np.array([rd[1], -rd[0]])
        if up[1] > 0:
            up = -up  # into the "reservoir" side: north
        dams.append({"name": dname, "x": round(float(rpnt[0]), 1), "z": round(float(rpnt[1]), 1), "dir": [round(float(up[0]), 4), round(float(up[1]), 4)],
                     "length_m": round(length_m, 1), "crest_m": round(hroad - 1.3, 1), "foot_m": round(min(foot, hroad - 25.0), 1),
                     "road_segment": bp[0], "parapets": False, "about": "the picture's dam: the road runs over its crest (a bridge on the wall)"})
        # the valley under the crest road: deep enough for the wall (the bridge spans it)
        yy2, xx2 = np.ogrid[:H, :W]
        L2 = length_m / M_PER_PX * 0.5
        dd = np.abs((xx2 - gx) * rd[0] + (yy2 - gz) * rd[1])
        across = np.abs((xx2 - gx) * up[0] + (yy2 - gz) * up[1])
        notch = (dd < L2 * 0.8) & (across < 3)
        land = np.where(notch, np.minimum(land, dams[-1]["foot_m"]), land)
    # ---------------------------------------------------------------- flyovers (the yellow zones)
    # at each crossing there, the road of higher rank passes over the other on a bridge
    rank = {"highway": 3, "main": 2, "secondary": 1, "rural": 0, "dirt": -1}
    overpasses = []
    for fx, fz in [(f[0] * M_PER_PX, f[1] * M_PER_PX) for f in FLYOVERS] + CROSS_FLY:
        near = []
        for sg in segments:
            pts = np.array(sg["points"])
            dd = float(np.min(np.hypot(pts[:, 0] - fx, pts[:, 1] - fz)))
            if dd < 90.0:
                near.append((dd, sg))
        roads_near = {}
        for dd, sg in sorted(near, key=lambda t: t[0]):
            roads_near.setdefault(sg["road"], (dd, sg))
        if len(roads_near) < 2:
            continue
        two = sorted(roads_near.values(), key=lambda t: t[0])[:2]
        up = max(two, key=lambda t: (rank[t[1]["category"]], t[1]["length_m"]))
        low = two[0] if up is two[1] else two[1]
        pts = np.array(up[1]["points"])
        k = int(np.argmin(np.hypot(pts[:, 0] - fx, pts[:, 1] - fz)))
        if any(o["road"] == up[1]["road"] and o["under"] == low[1]["road"] and math.hypot(o["x"] - pts[k][0], o["z"] - pts[k][1]) < 150.0 for o in overpasses):
            continue
        overpasses.append({"x": round(float(pts[k][0]), 1), "z": round(float(pts[k][1]), 1), "road": up[1]["road"],
                           "segment": up[1]["id"], "under": low[1]["road"], "clear_m": 7.5})
    print("flyovers: %d %s" % (len(overpasses), [(o["road"], o["under"]) for o in overpasses]))
    # ---------------------------------------------------------------- land cover
    lc = np.full((H, W), CLASSES.index("grassland"), np.uint8)
    lc[cls["forest"]] = CLASSES.index("forest")
    lc[cls["fields"]] = CLASSES.index("fields")
    lc[cls["rock"]] = CLASSES.index("rock")
    lc[cls["snow"]] = CLASSES.index("snow")
    votes = np.stack([ndi.uniform_filter((lc == c).astype(np.float32), 3) for c in range(len(CLASSES))])
    lc = votes.argmax(0).astype(np.uint8)
    lc[(lc == CLASSES.index("snow")) & (land < 1500.0)] = CLASSES.index("rock")
    # the valley floors are meadows: grey there is painted gravel, yards and towns, not rock
    lc[(lc == CLASSES.index("rock")) & valley & (land < 1300.0)] = CLASSES.index("grassland")
    lc[big_over] = CLASSES.index("forest")  # under the title, legend, scale: the forest of the rim
    lc[town] = CLASSES.index("urban")
    lc[cz] = CLASSES.index("beach")
    lc[lakes | rivers] = CLASSES.index("lake_river")
    counts = {c: int((lc == i).sum()) for i, c in enumerate(CLASSES)}
    world = {"width_m": MAP_W_M, "length_m": MAP_H_M, "area_km2": round(MAP_W_M * MAP_H_M / 1e6, 1),
             "axes": "X east (0 = west edge), Z south (0 = north edge), Y up; 1 unit = 1 m",
             "image_px": [W, H], "m_per_px": [M_PER_PX, M_PER_PX], "source_px": [SRC_W, SRC_H],
             "image_fit": {"mode": "top view of the slanted picture", "m_per_px": M_PER_PX, "offset_m": [0.0, 0.0], "image_rect_m": [0.0, 0.0, MAP_W_M, MAP_H_M]},
             "sector_m": 2000.0, "sectors": [int(math.ceil(MAP_W_M / 2000.0)), int(math.ceil(MAP_H_M / 2000.0))]}
    mapdata = {
        "version": 2, "name": "Swiss Alpine Map",
        "source_images": {"picture": "source_originals/alpine_map/" + SRC_NAME},
        "world": world,
        "categories": {"highway": {"speed": 100, "truck_speed": 80, "lanes": 2, "lane_w": 3.75, "surface": "asphalt", "divided": True},
                       "main": {"speed": 80, "truck_speed": 70, "lanes": 1, "lane_w": 3.5, "surface": "asphalt", "divided": False},
                       "secondary": {"speed": 60, "truck_speed": 50, "lanes": 1, "lane_w": 3.25, "surface": "asphalt", "divided": False},
                       "rural": {"speed": 40, "truck_speed": 40, "lanes": 1, "lane_w": 3.0, "surface": "asphalt", "divided": False},
                       "dirt": {"speed": 40, "truck_speed": 30, "lanes": 1, "lane_w": 3.0, "surface": "dirt", "divided": False}},
        "traced_km": {k: round(v, 2) for k, v in km.items()}, "traced_km_total": round(sum(km.values()), 2),
        "places": places_out, "sites": sites, "labels": labels_out, "nodes": nodes_out, "roads": roads_out, "segments": segments,
        "tunnels": tunnels_out, "dams": dams, "overpasses": overpasses, "dead_ends": DEAD_ENDS, "crossings": [], "components": 1,
        "lakes": [{k: v for k, v in L.items() if k != "mask"} | {"centre": [L["centre_px"][0] * M_PER_PX, L["centre_px"][1] * M_PER_PX]} for L in lks],
        "land_cover": {"cell_m": M_PER_PX, "size": [W, H], "classes": CLASSES, "cells_per_class": counts, "rows_rle": rle_rows(lc)},
    }
    with open(os.path.join(out_dir, "alpine_map.json"), "w") as f:
        json.dump(mapdata, f, ensure_ascii=False, separators=(",", ":"))
    terr = {
        "version": 2, "about": "Swiss Alpine Map heights, modelled from the picture (valleys, rock, snow, water) and the road grades",
        "world": world,
        "params": {"grade": GRADE, "m_per_px": M_PER_PX},
        "grids": {
            "land_h": grid(land, "int16", 0.25, "land height (m/4)"),
            "water_level": grid(water_level, "int16", 0.25, "water surface of the nearest lake / river (m/4)"),
            "water_sdf": grid(np.clip(sdf, -630, 630), "int8", 5.0, "signed distance to water (m/5), + land"),
            "sea_sdf": grid(np.full((H, W), 30000.0), "int16", 1.0, "no sea"),
            "road_dist": grid(np.minimum(road_dist, 5000.0), "uint8", 20.0, "distance to the nearest road (m/20)"),
            "cliff": grid(np.zeros((H, W)), "uint8", 1.0 / 255.0, "unused"),
            "high": grid(high, "uint8", 1.0 / 255.0, "snow / rock share around (0..1): height of the peaks"),
        },
        "reservoir": {},
        "dam": dams[0] if dams else {},
        "dams": dams,
        "tunnel_ridges": ridges,
        "lakes": [{"level_m": L["level_m"], "centre": [L["centre_px"][0] * M_PER_PX, L["centre_px"][1] * M_PER_PX], "area_km2": L["area_km2"]} for L in lks],
    }
    with open(os.path.join(out_dir, "alpine_terrain.json"), "w") as f:
        json.dump(terr, f, separators=(",", ":"))
    # ---------------------------------------------------------------- pictures
    # the terrain's colour: each class in its own colour, keeping some of the picture's hue (its
    # painted light and shade would be lit again in 3D)
    pal = {"grassland": (104, 152, 44), "fields": (150, 160, 70), "forest": (36, 70, 32), "mountain": (84, 98, 52),
           "rock": (128, 122, 112), "snow": (236, 239, 244), "urban": (104, 152, 44), "lake_river": (74, 84, 62), "beach": (150, 128, 96)}
    keep = {"grassland": 0.55, "fields": 0.55, "forest": 0.45, "mountain": 0.45, "rock": 0.35, "snow": 0.1, "urban": 0.15, "lake_river": 0.0, "beach": 0.35}
    lum_img = ndi.uniform_filter(clean.mean(-1), 3) + 1.0
    col = np.zeros_like(clean)
    for name, c in pal.items():
        mm = lc == CLASSES.index(name)
        if not mm.any():
            continue
        c = np.array(c, np.float32)
        scaled = clean[mm] * (c.mean() / lum_img[mm])[:, None]
        col[mm] = c * (1 - keep[name]) + np.clip(scaled, 0, 255) * keep[name]
    # where the title, legend and labels were: the class colour with a forest's mottle
    mot = ndi.gaussian_filter(np.random.default_rng(5).normal(0.0, 1.0, (H, W)), 1.5)[..., None] * 18.0
    col = np.where(ndi.binary_dilation(big_over, iterations=2)[..., None], np.array(pal["forest"], np.float32) + mot, col)
    col = ndi.uniform_filter(col, size=(3, 3, 1))
    Image.fromarray(col.clip(0, 255).astype(np.uint8)).save(os.path.join(out_dir, "terrain_color.png"))
    top.save(os.path.join(out_dir, "map_big.png"))
    ov = top.copy()
    d = ImageDraw.Draw(ov)
    ccol = {"highway": (255, 40, 40), "main": (255, 220, 0), "secondary": (0, 230, 255), "rural": (255, 0, 255), "dirt": (60, 255, 60)}
    for s in segments:
        d.line([(x / M_PER_PX, z / M_PER_PX) for x, z in s["points"]], fill=ccol[s["category"]], width=3)
    for nd in nodes_out:
        if nd["id"] in used:
            d.ellipse([nd["x"] / M_PER_PX - 3, nd["z"] / M_PER_PX - 3, nd["x"] / M_PER_PX + 3, nd["z"] / M_PER_PX + 3], outline=(255, 255, 255))
            d.text((nd["x"] / M_PER_PX + 4, nd["z"] / M_PER_PX + 2), nd["name"], fill=(255, 255, 255))
    for s in sites:
        c = {"fuel": (0, 120, 255), "garage": (255, 255, 255), "construction": (255, 200, 0)}[s["kind"]]
        d.rectangle([s["x"] / M_PER_PX - 5, s["z"] / M_PER_PX - 5, s["x"] / M_PER_PX + 5, s["z"] / M_PER_PX + 5], outline=c, width=2)
    ov.save(os.path.join(docs, "trazado_carreteras.jpg"), quality=88)
    hm = (np.clip(land / 3200.0, 0, 1) * 255).astype(np.uint8)
    shade = np.clip(128 + 0.12 * (np.gradient(land, axis=1) - np.gradient(land, axis=0)), 0, 255)
    rgb = np.stack([hm * 0.7 + shade * 0.3] * 3, -1)
    rgb[sdf < 0] = [40, 90, 200]
    Image.fromarray(rgb.astype(np.uint8)).save(os.path.join(docs, "alturas.jpg"), quality=88)
    lcol = np.array([(0, 0, 0), (40, 90, 200), (250, 250, 250), (200, 60, 60), (130, 120, 110), (200, 170, 110), (80, 90, 50), (30, 70, 30), (110, 160, 50), (200, 190, 80), (0, 0, 0)], np.uint8)
    Image.fromarray(lcol[lc]).save(os.path.join(docs, "cobertura.png"))
    print("roads %d, segments %d, nodes %d (used %d), km %s total %.1f" % (len(roads_out), len(segments), len(nodes_out), len(used), {k: round(v, 1) for k, v in km.items()}, sum(km.values())))
    print("heights: land %.0f..%.0f m, lakes %d %s" % (land.min(), land.max(), len(lks), [(round(L["centre_px"][0]), round(L["centre_px"][1]), round(L["level_m"]), round(L["area_km2"], 1)) for L in lks]))
    print("node heights changed:", {k: round(nh[k]) for k in NODE_H if abs(nh[k] - NODE_H[k]) > 20})
    print("tunnels", tunnels_out)
    print("dams", [(dm["name"], dm["crest_m"], dm["foot_m"], dm["road_segment"]) for dm in dams])
    print("land cover", counts)
    print("sites far from a road:", [(s["id"], s["road_distance_m"]) for s in sites if s["road_distance_m"] > 300])
    print("places far from a road:", [(p["name"], p["road_distance_m"]) for p in places_out if p["road_distance_m"] > 400])


if __name__ == "__main__":
    main()
