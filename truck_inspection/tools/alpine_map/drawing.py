"""The owner's drawings over the map picture (19 Dec 2026), read by build_alpine_map.py:

  marcas_carreteras.jpg   red: the roads (asphalt); green: the dirt roads
  marcas_agua.jpg         blue: where the water is (outlines around the lakes and rivers)
  marcas_puentes.jpg      yellow: where the roads are bridges or pass over each other

The owner's words: "no lo hagas exacto a como te lo marque porque está irregular, guíate con el
mapa original". So the strokes give the network (which roads exist and how they connect) and the
places; the road lines themselves are then traced along the roads painted in the picture, in a
narrow corridor around the stroke (build_alpine_map.trace_roads), and the water's shape is the
picture's water inside the outlines.

All in the ORIGINAL picture's pixels (1672 x 941).
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from skimage.morphology import skeletonize

PICTURE = "mapa_alpino_suizo.png"
ROADS_FILE = "marcas_carreteras.jpg"
WATER_FILE = "marcas_agua.jpg"
BRIDGES_FILE = "marcas_puentes.jpg"


def _marks(src, name):
    o = np.asarray(Image.open(os.path.join(src, PICTURE)).convert("RGB")).astype(int)
    a = np.asarray(Image.open(os.path.join(src, name)).convert("RGB")).astype(int)
    assert a.shape == o.shape, (name, a.shape)
    d = np.abs(a - o).sum(-1)
    return a[..., 0], a[..., 1], a[..., 2], d


def _components(m, min_size):
    lab, n = ndi.label(m, structure=np.ones((3, 3)))
    if n == 0:
        return m
    sizes = ndi.sum(m, lab, range(1, n + 1))
    return np.isin(lab, 1 + np.nonzero(sizes >= min_size)[0])


def stroke_masks(src):
    R, G, B, d = _marks(src, ROADS_FILE)
    red = _components((R > 200) & (G < 140) & (B < 140) & (d > 60), 25)
    green = _components((G > 170) & (R < 140) & (B < 150) & (d > 60), 25)
    return red, green


def water_zones(src):
    """Filled outlines: everything the blue strokes enclose (the ends of a river's two lines
    closed), plus a margin."""
    R, G, B, d = _marks(src, WATER_FILE)
    blue = _components((B > 180) & (R < 120) & (d > 60), 40)
    closed = ndi.binary_closing(ndi.binary_dilation(blue, iterations=2), structure=np.ones((9, 9)), iterations=2)
    filled = ndi.binary_fill_holes(closed)
    return ndi.binary_dilation(filled, iterations=3), filled, blue


def bridge_zones(src):
    """Filled yellow ellipses (the small yellow specks of the construction signs dropped)."""
    R, G, B, d = _marks(src, BRIDGES_FILE)
    yel = _components((R > 200) & (G > 150) & (B < 120) & (d > 60), 150)
    closed = ndi.binary_closing(ndi.binary_dilation(yel, iterations=2), structure=np.ones((7, 7)), iterations=2)
    return ndi.binary_fill_holes(closed)


# ------------------------------------------------------------------ strokes -> graph
def _nbrs(sk, y, x):
    H, W = sk.shape
    out = []
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dy == 0 and dx == 0:
                continue
            yy, xx = y + dy, x + dx
            if 0 <= yy < H and 0 <= xx < W and sk[yy, xx]:
                out.append((yy, xx))
    return out


def _join_ends(sk, maxgap=40):
    """Two loose ends facing each other (a stroke the hand broke off and started again): joined,
    when the gap is short and runs on in the strokes' own directions."""
    ys, xs = np.nonzero(sk)
    ends = [(int(y), int(x)) for y, x in zip(ys, xs) if len(_nbrs(sk, y, x)) == 1]

    def way(e):
        seen = [e]
        cur = e
        for _ in range(10):
            nx = [q for q in _nbrs(sk, *cur) if q not in seen]
            if not nx:
                break
            cur = nx[0]
            seen.append(cur)
        v = np.array([e[1] - cur[1], e[0] - cur[0]], float)
        n = math.hypot(*v)
        return v / n if n > 0 else v, set(seen)

    info = {e: way(e) for e in ends}
    im = Image.fromarray(np.zeros(sk.shape, np.uint8))
    dr = ImageDraw.Draw(im)
    used = set()
    pairs = []
    for i, a in enumerate(ends):
        for b in ends[i + 1:]:
            if b in info[a][1]:
                continue
            d = math.hypot(a[0] - b[0], a[1] - b[1])
            if d > maxgap or d < 1.0:
                continue
            ab = np.array([b[1] - a[1], b[0] - a[0]], float) / d
            if float(np.dot(info[a][0], ab)) > 0.3 and float(np.dot(info[b][0], -ab)) > 0.3:
                pairs.append((d, a, b))
    for d, a, b in sorted(pairs):
        if a in used or b in used:
            continue
        used.add(a)
        used.add(b)
        dr.line([(a[1], a[0]), (b[1], b[0])], fill=255, width=1)
    return skeletonize(sk | (np.asarray(im) > 0))


def _bridge_gaps(sk, maxgap=14):
    """A stroke's loose end joined to the nearest other stroke within maxgap px (the drawing's
    breaks and its strokes that stop just short of another)."""
    ys, xs = np.nonzero(sk)
    pts = np.c_[ys, xs]
    ends = [(y, x) for y, x in zip(ys, xs) if len(_nbrs(sk, y, x)) == 1]
    im = Image.fromarray(np.zeros(sk.shape, np.uint8))
    dr = ImageDraw.Draw(im)
    for y, x in ends:
        seen = {(y, x)}
        front = [(y, x)]
        for _ in range(16):
            nf = []
            for p in front:
                for q in _nbrs(sk, *p):
                    if q not in seen:
                        seen.add(q)
                        nf.append(q)
            front = nf
        dd = np.hypot(pts[:, 0] - y, pts[:, 1] - x)
        cand = [(dd[k], pts[k]) for k in np.nonzero(dd <= maxgap)[0] if (int(pts[k][0]), int(pts[k][1])) not in seen]
        if cand:
            _, q = min(cand, key=lambda c: c[0])
            dr.line([(x, y), (int(q[1]), int(q[0]))], fill=255, width=1)
    return skeletonize(sk | (np.asarray(im) > 0))


def _trace(sk):
    ys, xs = np.nonzero(sk)
    deg = {(int(y), int(x)): len(_nbrs(sk, y, x)) for y, x in zip(ys, xs)}
    nodes = {p for p, k in deg.items() if k != 2}
    edges = []
    seen = set()
    for n in nodes:
        for q in _nbrs(sk, *n):
            if (n, q) in seen:
                continue
            path = [n, q]
            prev, cur = n, q
            while cur not in nodes:
                nx = [r for r in _nbrs(sk, *cur) if r != prev and r not in path[-3:]]
                if not nx:
                    break
                prev, cur = cur, nx[0]
                path.append(cur)
            seen.add((n, q))
            seen.add((path[-1], path[-2]))
            edges.append(path)
    # closed loops without any node (a ring stroke): one edge from an arbitrary pixel
    return nodes, edges, deg


def _skeleton(mask, min_spur=12):
    m = ndi.binary_closing(ndi.binary_dilation(mask, iterations=1), iterations=2)
    sk = skeletonize(m)
    sk = _join_ends(sk)
    sk = _bridge_gaps(sk)
    for _ in range(4):
        nodes, edges, deg = _trace(sk)
        removed = False
        for e in edges:
            a, b = e[0], e[-1]
            if len(e) < min_spur and (deg.get(a) == 1) != (deg.get(b) == 1):
                for p in e[1:-1] + [a if deg.get(a) == 1 else b]:
                    sk[p] = False
                removed = True
        if not removed:
            break
        sk = skeletonize(sk)
    return sk


class Graph:
    """Nodes: clusters of the skeleton's ends and junction pixels (within MERGE px of each other);
    edges: the stroke between two of them, as (node a, node b, [(x, y) ...])."""
    MERGE = 7.0

    def __init__(self, sk, kind):
        nodes, edges, deg = _trace(sk)
        pts = sorted(nodes)
        cl = {}
        centres = []
        for p in pts:
            for i, c in enumerate(centres):
                if math.hypot(p[0] - c[0][0], p[1] - c[0][1]) <= self.MERGE:
                    c[1].append(p)
                    cl[p] = i
                    break
            else:
                cl[p] = len(centres)
                centres.append([p, [p]])
        self.kind = kind
        self.node_xy = []
        self.node_end = []
        for c in centres:
            arr = np.array(c[1], float)
            self.node_xy.append((float(arr[:, 1].mean()), float(arr[:, 0].mean())))
            self.node_end.append(all(deg.get(p) == 1 for p in c[1]) and len(c[1]) == 1)
        self.edges = []
        for e in edges:
            a, b = cl.get(e[0]), cl.get(e[-1])
            if a is None or b is None:
                continue
            if a == b and len(e) < 120:
                continue  # inside a junction cluster, or a little curl of the stroke (no road)
            line = [(float(x), float(y)) for y, x in e]
            self.edges.append([a, b, line])
        self._dedupe()

    def _dedupe(self):
        """Two parallel edges between the same two nodes, nearly the same length: one road."""
        out = []
        for a, b, line in self.edges:
            L = _length(line)
            dup = False
            for a2, b2, l2 in out:
                if {a, b} == {a2, b2} and abs(_length(l2) - L) < 0.25 * max(L, 1.0) and L < 60:
                    dup = True
            if not dup:
                out.append([a, b, line])
        self.edges = out

    def drop_stubs(self, max_len=26.0):
        """Short pieces that end in nothing (left of a crossing the hand drew a little long)."""
        changed = True
        while changed:
            changed = False
            for k, (a, b, line) in enumerate(self.edges):
                if a != b and (self.degree(a) == 1 or self.degree(b) == 1) and _length(line) < max_len \
                        and not (self.degree(a) == 1 and self.degree(b) == 1):
                    del self.edges[k]
                    changed = True
                    break
        self.merge_through()

    def ends_to_nodes(self, max_d=34.0):
        """A road that ends a little short of a junction ahead of it (the stroke stopped before
        the other): joined to that junction."""
        for n in range(len(self.node_xy)):
            if self.degree(n) != 1:
                continue
            k = next(i for i, (a, b, _) in enumerate(self.edges) if a == n or b == n)
            a, b, line = self.edges[k]
            d = _dir_at(line, a == n)  # from the end into the road
            x, y = self.node_xy[n]
            best = None
            for m in range(len(self.node_xy)):
                if m == n or self.degree(m) < 2 or m in (a, b):
                    continue
                v = np.array([self.node_xy[m][0] - x, self.node_xy[m][1] - y])
                dist = float(np.hypot(*v))
                if dist <= max_d and dist > 0 and float(np.dot(-d, v / dist)) > 0.5 and (best is None or dist < best[0]):
                    best = (dist, m)
            if best is None:
                continue
            m = best[1]
            q = self.node_xy[m]
            if a == n:
                self.edges[k] = [m, b, [q] + line]
            else:
                self.edges[k] = [a, m, line + [q]]

    def join_loose_ends(self, max_d=32.0):
        """Two roads that end close to each other (the drawing's strokes stop at both sides of
        a gap): one node for both, so the road goes on."""
        ends = [n for n in range(len(self.node_xy)) if self.degree(n) == 1]
        done = set()
        for i in ends:
            for j in ends:
                if j <= i or i in done or j in done:
                    continue
                if math.hypot(self.node_xy[i][0] - self.node_xy[j][0], self.node_xy[i][1] - self.node_xy[j][1]) <= max_d:
                    mid = ((self.node_xy[i][0] + self.node_xy[j][0]) * 0.5, (self.node_xy[i][1] + self.node_xy[j][1]) * 0.5)
                    self.node_xy[i] = mid
                    for e in self.edges:
                        if e[0] == j:
                            e[0] = i
                            e[2] = [mid] + e[2]
                        if e[1] == j:
                            e[1] = i
                            e[2] = e[2] + [mid]
                        if e[0] == i and e[2][0] != mid:
                            e[2] = [mid] + e[2]
                        if e[1] == i and e[2][-1] != mid:
                            e[2] = e[2] + [mid]
                    done.update((i, j))
        self.merge_through()

    def degree(self, n):
        return sum((a == n) + (b == n) for a, b, _ in self.edges)

    def merge_through(self):
        """Nodes where exactly two edges meet are no junction: the two edges become one."""
        changed = True
        while changed:
            changed = False
            for n in range(len(self.node_xy)):
                inc = [k for k, (a, b, _) in enumerate(self.edges) if a == n or b == n]
                if len(inc) != 2 or inc[0] == inc[1]:
                    continue
                e1, e2 = self.edges[inc[0]], self.edges[inc[1]]
                if e1[0] == e1[1] or e2[0] == e2[1]:
                    continue
                l1 = e1[2] if e1[1] == n else e1[2][::-1]
                a1 = e1[0] if e1[1] == n else e1[1]
                l2 = e2[2] if e2[0] == n else e2[2][::-1]
                b2 = e2[1] if e2[0] == n else e2[0]
                if a1 == b2:
                    continue
                new = [a1, b2, l1 + l2[1:]]
                for k in sorted(inc, reverse=True):
                    del self.edges[k]
                self.edges.append(new)
                changed = True
                break


def _length(line):
    a = np.array(line)
    return float(np.sum(np.hypot(*np.diff(a, axis=0).T))) if len(a) > 1 else 0.0


def _dir_at(line, at_start, span=10):
    a = np.array(line)
    if at_start:
        v = a[min(span, len(a) - 1)] - a[0]
    else:
        v = a[max(len(a) - 1 - span, 0)] - a[-1]
    n = math.hypot(*v)
    return v / n if n > 0 else v


def split_flyovers(g, zone):
    """In the yellow zones a crossing of two strokes is not a junction: the roads pass over each
    other. A node there with four edges: the two pairs that go straightest through become two
    separate edges (no shared node); returns the crossing points."""
    flyovers = []
    for n in range(len(g.node_xy)):
        x, y = g.node_xy[n]
        if not zone[int(round(y)), int(round(x))]:
            continue
        inc = [k for k, (a, b, _) in enumerate(g.edges) if (a == n) != (b == n)]
        if len(inc) != 4:
            continue
        dirs = {}
        for k in inc:
            a, b, line = g.edges[k]
            dirs[k] = _dir_at(line, a == n)
        best = None
        for i in range(4):
            for j in range(i + 1, 4):
                rest = [k for k in inc if k not in (inc[i], inc[j])]
                s = float(np.dot(dirs[inc[i]], dirs[inc[j]])) + float(np.dot(dirs[rest[0]], dirs[rest[1]]))
                if best is None or s < best[0]:
                    best = (s, (inc[i], inc[j]), tuple(rest))
        new_edges = []
        for pair in (best[1], best[2]):
            e1, e2 = g.edges[pair[0]], g.edges[pair[1]]
            l1 = e1[2] if e1[1] == n else e1[2][::-1]
            a1 = e1[0] if e1[1] == n else e1[1]
            l2 = e2[2] if e2[0] == n else e2[2][::-1]
            b2 = e2[1] if e2[0] == n else e2[0]
            new_edges.append([a1, b2, l1 + l2[1:]])
        for k in sorted(inc, reverse=True):
            del g.edges[k]
        g.edges.extend(new_edges)
        flyovers.append((x, y))
    return flyovers


def network(src, wide_mask_orig, main_hint_orig=None):
    """The road network of the drawing: (nodes {name: (x, y)}, roads [(id, name, category,
    [node, via, ..., node])], flyovers [(x, y)], dead ends [node names]). Categories: a red road
    mostly along the picture's wide grey bands is a highway, a long red road between towns a main
    road, the other red roads secondary, the green ones dirt roads."""
    red, green = stroke_masks(src)
    yel = bridge_zones(src)
    gr = Graph(_skeleton(red), "red")
    gr.ends_to_nodes()
    fly = split_flyovers(gr, yel)
    gr.merge_through()
    gr.drop_stubs()
    gr.join_loose_ends()
    gg = Graph(_skeleton(green), "green")
    # two dirt tracks between the same two points (a loop the hand drew): the longer one only
    keep = {}
    for e in gg.edges:
        key = tuple(sorted((e[0], e[1])))
        if key not in keep or _length(e[2]) > _length(keep[key][2]):
            keep[key] = e
    gg.edges = list(keep.values())
    gg.merge_through()
    nodes = {}
    roads = []
    ends = []
    # red nodes
    for i, (x, y) in enumerate(gr.node_xy):
        if gr.degree(i) == 0:
            continue
        nodes["R%03d" % i] = (x, y)
    # green nodes: an end on or next to a red road is that red road's node (a new junction there)
    gmap = {}
    for i, (x, y) in enumerate(gg.node_xy):
        if gg.degree(i) == 0:
            continue
        best = None
        for k, (a, b, line) in enumerate(gr.edges):
            arr = np.array(line)
            dd = np.hypot(arr[:, 0] - x, arr[:, 1] - y)
            j = int(np.argmin(dd))
            if dd[j] < 18 and (best is None or dd[j] < best[0]):
                best = (float(dd[j]), k, j)
        if best is not None and gg.degree(i) == 1:
            _, k, j = best
            a, b, line = gr.edges[k]
            # split the red edge at j (unless near its ends: then its end node)
            if j < 6:
                gmap[i] = "R%03d" % a
            elif j > len(line) - 7:
                gmap[i] = "R%03d" % b
            else:
                name = "J%03d" % len(nodes)
                nodes[name] = line[j]
                gr.node_xy.append(line[j])
                ni = len(gr.node_xy) - 1
                gr.edges[k] = [a, ni, line[:j + 1]]
                gr.edges.append([ni, b, line[j:]])
                nodes["R%03d" % ni] = line[j]
                del nodes[name]
                gmap[i] = "R%03d" % ni
        else:
            gmap[i] = "G%03d" % i
            nodes["G%03d" % i] = (x, y)
    # red edges -> roads; small isolated pieces dropped
    lab_ok = set()
    adj = {}
    for a, b, _ in gr.edges:
        adj.setdefault(a, set()).add(b)
        adj.setdefault(b, set()).add(a)
    # the main component(s): keep components over 300 px of road
    comp = {}
    cid = 0
    for n in adj:
        if n in comp:
            continue
        stack = [n]
        comp[n] = cid
        while stack:
            u = stack.pop()
            for v in adj[u]:
                if v not in comp:
                    comp[v] = cid
                    stack.append(v)
        cid += 1
    comp_len = {}
    for a, b, line in gr.edges:
        comp_len[comp[a]] = comp_len.get(comp[a], 0.0) + _length(line)
    rank = []
    for a, b, line in gr.edges:
        if comp_len[comp[a]] < 300.0:
            continue
        arr = np.array(line)
        xi = np.clip(arr[:, 0].astype(int), 0, wide_mask_orig.shape[1] - 1)
        yi = np.clip(arr[:, 1].astype(int), 0, wide_mask_orig.shape[0] - 1)
        hw_share = float(wide_mask_orig[yi, xi].mean())
        main_share = float(main_hint_orig[yi, xi].mean()) if main_hint_orig is not None else 0.0
        L = _length(line)
        # a highway: mostly on the picture's wide grey bands; a main road: a long road (over
        # 140 px, about 6 km) of the drawing that is no highway; the rest secondary
        cat = "highway" if hw_share > 0.4 and L > 25 else ("main" if (main_share > 0.5 or L > 140.0) else "secondary")
        rank.append((cat, L, a, b, line))
    order = {"highway": 0, "main": 1, "secondary": 2}
    rank.sort(key=lambda r: (order[r[0]], -r[1]))
    count = {"highway": 0, "main": 0, "secondary": 0}
    prefix = {"highway": "A", "main": "M", "secondary": "S"}
    for cat, L, a, b, line in rank:
        count[cat] += 1
        rid = "%s%d" % (prefix[cat], count[cat])
        roads.append((rid, rid if cat == "highway" else "", cat, ["R%03d" % a] + _vias(line) + ["R%03d" % b]))
    for i, (a, b, line) in enumerate(gg.edges):
        rid = "D%d" % (i + 1)
        roads.append((rid, "", "dirt", [gmap[a]] + _vias(line) + [gmap[b]]))
    used = {s for r in roads for s in r[3] if isinstance(s, str)}
    nodes = {k: v for k, v in nodes.items() if k in used}
    deg = {}
    for r in roads:
        for s in (r[3][0], r[3][-1]):
            deg[s] = deg.get(s, 0) + 1
    ends = [k for k, v in deg.items() if v == 1]
    return nodes, roads, fly, ends


def _vias(line, step=22.0):
    """Points along the stroke every `step` px (the corridor of the path search follows them)."""
    a = np.array(line, float)
    if len(a) < 3:
        return []
    c = np.r_[0.0, np.cumsum(np.hypot(*np.diff(a, axis=0).T))]
    L = c[-1]
    n = int(L / step)
    out = []
    for k in range(1, n):
        s = k * L / n
        out.append((float(np.interp(s, c, a[:, 0])), float(np.interp(s, c, a[:, 1]))))
    return out
