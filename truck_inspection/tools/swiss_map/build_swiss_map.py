#!/usr/bin/env python3
"""Swiss Alps world: builds the game data from the three reference images.

  imagen1_relieve_color.png    IMAGE 1: landscape (snow, rock, forest, meadows, water, towns): land
                               cover, lakes, rivers, the terrain's colour map, the minimap picture
  imagen2_carreteras.png       IMAGE 2: road network: every road is traced on its white lines; its
                               grey areas are the valley floors (used for the heights)
  imagen3_nombres_leyenda.png  IMAGE 3: names: places, passes, tunnels, lakes, dam, rivers, road
                               numbers; the big in-game map picture

The three images are 1324 x 1188 px and aligned pixel for pixel. One world frame for everything:
X east, Z south, origin at the images' top-left corner, M_PER_PX metres per pixel. The 3D world,
the big map and the minimap all read these files, so they cannot disagree.

Writes (into the data folder given, normally data/swiss_map):
  swiss_map.json       places, labels, nodes, roads, segments (polylines in metres), tunnels,
                       land cover (RLE)  — same schema as the old master map (MasterWorld)
  swiss_terrain.json   height grids (land_h, water_level, water_sdf, sea_sdf, road_dist, cliff),
                       the dam and the tunnel ridges  — read by MasterTerrainModel
  terrain_color.png    IMAGE 1 with the drawn roads, labels and town symbols painted out
                       (the terrain's large-scale colour)
  map_big.png          IMAGE 3 (the full map); the minimap draws terrain_color.png
and docs pictures (trace overlay, height map) into the docs folder given.

python3 tools/swiss_map/build_swiss_map.py source_originals/swiss_map data/swiss_map docs/swiss_map
Needs numpy, scipy, Pillow, scikit-image.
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

M_PER_PX = 32.0  # see docs/SWISS_MAP.md: the scale bar (79 m/px) would make a 105 km map
W_PX, H_PX = 1324, 1188

# ------------------------------------------------------------------ the road network (image px)
# Junctions, ends and places on the roads. Each road lists its nodes in order, with via points
# (x, y) that keep the path search on the right line of IMAGE 2 where two lines run close.
NODES = {
    "W_EDGE": (0, 338), "J_SAM_W": (92, 297), "LAKE_S": (68, 190), "N_EDGE1": (42, 6), "W_EDGE2": (0, 164),
    "SAMEDAN": (240, 322), "J_SAM_S": (248, 338), "LEIDICO": (250, 355), "J_LEI": (302, 345),
    "J_VALS_N": (405, 302), "VALS": (461, 356), "J_C1": (562, 478), "J_C2": (452, 558), "J_C3": (650, 515),
    "J_LEI_S": (322, 563), "APPERMATT": (350, 566),
    "J_N4": (372, 262), "N_END4": (330, 162), "J_N2": (462, 222), "N_EDGE2": (347, 42), "J_AROSA_N": (648, 140),
    "N_EDGE3": (777, 2), "AROSA_C": (688, 203), "J_AROSA_W": (672, 226),
    "J_AROSA": (700, 228), "GERISTEIN": (862, 220), "J_TH_N": (1122, 272), "J_HW5": (900, 238),
    "J_N5": (962, 145), "N_EDGE5": (985, 2),
    "THUSIS": (1139, 278), "J_H9": (1247, 150), "N_EDGE7": (1185, 2), "NE_EDGE": (1323, 82),
    "J_TE": (1168, 415), "E_EDGE3": (1323, 405), "DAVOS_S": (1190, 712),
    "J_ANDERMATT": (806, 438), "ZEMEZ": (1023, 383),
    "SB_N": (893, 583), "J_OBERALP_E": (970, 737), "PLUETA": (1157, 772), "J_DV": (1238, 652),
    "E_EDGE2": (1323, 634), "N_END_DV": (1268, 542),
    "FURKA": (812, 812), "OBERALP_W": (668, 688), "FURKE": (525, 745), "J_SAL": (543, 637),
    "BIASCS": (509, 958), "J_BIASCA_N": (745, 950), "BIASCA": (779, 1026),
    "J_ZAMB": (962, 1003), "J_S1": (1015, 1004), "J_EAST": (1187, 1004), "E_EDGE": (1323, 988),
    "S_EDGE2": (1033, 1187), "S_EDGE3": (1232, 1187), "S_END1": (925, 1110), "J_S0": (905, 1006),
    "SW_EDGE": (662, 1160), "W_END_S": (498, 1095), "J_SW": (372, 988), "J_ZM": (372, 1112),
    "ZERMATT": (345, 1128), "S_EDGE1": (378, 1187),
    "GSTAAD_S": (277, 910), "GSTAAD_N": (215, 832), "VALE": (124, 702), "CUEZ": (222, 681), "W_EDGE3": (0, 1020),
    "GRIMSEL": (429, 823), "J_GR1": (368, 712), "LIS": (100, 535), "J_SBF": (514, 890),
    "ALTIGA_S": (662, 592), "J_ALT_E": (785, 627), "LAKO": (1030, 548),
}
# (id, name, category, nodes and via points). Highways and main roads: the orange / yellow roads of
# IMAGE 1 and the wide roads of IMAGE 2; the rest are the white roads of IMAGE 2.
ROADS = [
    ("A1", "A1", "highway", ["SAMEDAN", "J_N4", (400, 262), "J_N2", (560, 232), "J_AROSA_W", "J_AROSA", (800, 232),
                             "J_HW5", (1000, 268), "J_TH_N", "THUSIS", (1200, 200), "J_H9", "NE_EDGE"]),
    ("A7", "A7 / A2", "highway", ["J_AROSA", "J_ANDERMATT", (860, 490), "SB_N"]),
    ("N2", "San Bernardino", "main", ["SB_N", (942, 624), (962, 700), "J_OBERALP_E", (987, 884), (962, 940), "J_ZAMB"]),
    ("N1", "", "main", ["W_EDGE", "J_SAM_W", (170, 318), "SAMEDAN"]),
    ("N3", "", "main", ["BIASCA", (850, 1005), "J_S0", "J_ZAMB", "J_S1", (1080, 1000), "J_EAST", "E_EDGE"]),
    ("N4", "", "main", ["J_BIASCA_N", "BIASCA", (767, 1074), (752, 1114), "SW_EDGE", (600, 1125), "W_END_S"]),
    ("S01", "", "secondary", ["N_EDGE1", (78, 100), "LAKE_S", "J_SAM_W"]),
    ("S02", "", "secondary", ["W_EDGE2", (35, 178), "LAKE_S"]),
    ("S03", "", "secondary", ["SAMEDAN", "J_SAM_S", "LEIDICO", (225, 400), (130, 445), (75, 500), "LIS", (50, 600),
                              (90, 690), "VALE", (175, 690), "CUEZ", (300, 692), "J_GR1", (380, 760), "GRIMSEL",
                              (470, 815), (515, 790), "FURKE", (580, 720), (640, 700), "OBERALP_W", (760, 730),
                              (790, 780), "FURKA", (900, 770), "J_OBERALP_E"]),
    ("S04", "", "secondary", ["J_SAM_S", "J_LEI", (350, 330), "J_VALS_N", "VALS", (500, 385), (540, 430), "J_C1"]),
    ("S05", "", "secondary", ["LIS", (150, 550), (250, 560), "J_LEI_S", "APPERMATT", (420, 560), "J_C2", (455, 500),
                              "J_C1", (620, 488), "J_C3", (712, 470), (762, 445), "J_ANDERMATT"]),
    ("S06", "", "secondary", ["J_LEI_S", (325, 500), (320, 400), "J_LEI"]),
    ("S07", "", "secondary", ["APPERMATT", (362, 620), "J_GR1"]),
    ("S08", "", "secondary", ["GRIMSEL", (480, 740), "J_SAL", (610, 605), "ALTIGA_S", (720, 610), "J_ALT_E"]),
    ("S09", "", "secondary", ["J_SAL", (556, 590), "J_C1"]),
    ("S10", "", "secondary", ["FURKE", (512, 850), "J_SBF", "BIASCS"]),
    ("S11", "", "secondary", ["J_SBF", (565, 886), (635, 888), (570, 897), (635, 905), (570, 915), (640, 921),
                              (700, 935), "J_BIASCA_N"]),
    ("S12", "", "secondary", ["S_EDGE1", "J_ZM", (375, 1050), "J_SW", (440, 975), "BIASCS", (620, 950), "J_BIASCA_N"]),
    ("S13", "", "secondary", ["J_SW", (330, 925), "GSTAAD_S", (250, 870), "GSTAAD_N", (145, 820), (120, 770), "VALE"]),
    ("S14", "", "secondary", ["W_EDGE3", (75, 975), (150, 945), (230, 912), "GSTAAD_S"]),
    ("S15", "", "rural", ["J_ZM", "ZERMATT", (295, 1138)]),
    ("S16", "", "secondary", ["J_OBERALP_E", (1060, 760), (1110, 775), "PLUETA", (1185, 860), (1217, 959), "J_EAST"]),
    ("S17", "", "secondary", ["PLUETA", (1192, 722), "J_DV", "E_EDGE2"]),
    ("S18", "", "rural", ["J_DV", (1262, 600), "N_END_DV"]),
    ("S19", "", "secondary", ["J_ANDERMATT", (900, 425), (980, 410), "ZEMEZ", (1090, 340), "J_TH_N"]),
    ("S20", "", "secondary", ["SB_N", (990, 575), "LAKO", (1090, 470), "J_TE", (1165, 350), "THUSIS"]),
    ("S21", "", "secondary", ["J_TE", (1175, 500), (1180, 600), "DAVOS_S"]),
    ("S22", "", "secondary", ["J_TE", (1240, 412), "E_EDGE3"]),
    ("S23", "", "secondary", ["N_EDGE2", (400, 95), (430, 150), "J_N2"]),
    ("S24", "", "rural", ["N_END4", (350, 250), "J_N4"]),
    ("S25", "", "secondary", ["J_N2", (520, 165), (600, 152), "J_AROSA_N", (700, 90), "N_EDGE3"]),
    ("S26", "", "secondary", ["J_AROSA_N", (675, 180), "AROSA_C", "J_AROSA_W"]),
    ("S27", "", "secondary", ["AROSA_C", (760, 205), "GERISTEIN", (960, 235), (1060, 252), "J_TH_N"]),
    ("S28", "", "secondary", ["N_EDGE5", (975, 100), "J_N5", (915, 195), "J_HW5"]),
    ("S29", "", "secondary", ["N_EDGE7", (1200, 60), (1225, 120), "J_H9"]),
    ("S30", "", "secondary", ["J_S1", (1025, 1100), "S_EDGE2"]),
    ("S31", "", "secondary", ["J_EAST", (1215, 1100), "S_EDGE3"]),
    ("S32", "", "rural", ["J_S0", (915, 1060), "S_END1"]),
    ("S33", "", "rural", ["J_C3", (645, 560), "ALTIGA_S"]),
]
# Tunnels drawn on IMAGE 1 / named on IMAGE 3: road, portal points (image px)
TUNNELS = [
    ("N2", "San Bernardino Tunnel", (903, 598), (944, 630)),
    ("N2", "", (967, 744), (980, 778)),  # the unnamed black tunnel at Oberalp (IMAGE 1)
    ("N2", "San Zambruno Tess Tunne", (949, 942), (960, 992)),
    ("A7", "Gor Sotafiehe Tunnel", (701, 241), (711, 269)),
]
# Heights wanted at the nodes (m); the builder lowers / raises them until every road between two
# nodes is drivable for a loaded truck (GRADE). Valleys low in the north and the south, passes high.
NODE_H = {
    "W_EDGE": 640, "J_SAM_W": 620, "LAKE_S": 640, "N_EDGE1": 900, "W_EDGE2": 760, "SAMEDAN": 600, "J_SAM_S": 605,
    "LEIDICO": 620, "J_LEI": 640, "J_VALS_N": 700, "VALS": 820, "J_C1": 1180, "J_C2": 1150, "J_C3": 1260,
    "J_LEI_S": 1000, "APPERMATT": 1060, "J_N4": 590, "N_END4": 900, "J_N2": 580, "N_EDGE2": 1050,
    "J_AROSA_N": 700, "N_EDGE3": 950, "AROSA_C": 580, "J_AROSA_W": 570, "J_AROSA": 570, "GERISTEIN": 560,
    "J_TH_N": 520, "J_HW5": 550, "J_N5": 760, "N_EDGE5": 1000, "THUSIS": 510, "J_H9": 480, "N_EDGE7": 800,
    "NE_EDGE": 450, "J_TE": 700, "E_EDGE3": 900, "DAVOS_S": 1150, "J_ANDERMATT": 820, "ZEMEZ": 1150,
    "SB_N": 1120, "J_OBERALP_E": 1150, "PLUETA": 1300, "J_DV": 1250, "E_EDGE2": 1300, "N_END_DV": 1400,
    "FURKA": 1700, "OBERALP_W": 1950, "FURKE": 1600, "J_SAL": 1350, "BIASCS": 700, "J_BIASCA_N": 420,
    "BIASCA": 380, "J_ZAMB": 420, "J_S1": 410, "J_EAST": 400, "E_EDGE": 380, "S_EDGE2": 600, "S_EDGE3": 500,
    "S_END1": 650, "J_S0": 410, "SW_EDGE": 350, "W_END_S": 450, "J_SW": 620, "J_ZM": 900, "ZERMATT": 1000,
    "S_EDGE1": 1000, "GSTAAD_S": 800, "GSTAAD_N": 950, "VALE": 950, "CUEZ": 1050, "W_EDGE3": 900,
    "GRIMSEL": 1350, "J_GR1": 1200, "LIS": 900, "J_SBF": 1000, "ALTIGA_S": 1200, "J_ALT_E": 1240, "LAKO": 1000,
}
GRADE = {"highway": 0.045, "main": 0.06, "secondary": 0.07, "rural": 0.08}

# ------------------------------------------------------------------ places (IMAGE 3, image px)
# kind: city (red dot), village (black dot), industrial (the grey industrial area), service (the
# unnamed red square of the map, at the junction east of the Tess tunnel)
PLACES = [
    ("arosa", "Arosa", "city", (680, 205)), ("samedan", "Samedan", "city", (256, 314)),
    ("thusis", "Thusis", "city", (1139, 276)), ("biasca", "Biasca", "city", (778, 1028)),
    ("luen", "Lüen di Horgenstein", "industrial", (600, 198)),
    ("lugenker", "Lugenker se Rut-e-vuda", "village", (615, 250)),
    ("cuntsers", "Cuntsers Corteso", "village", (699, 274)), ("geristein", "Geristein", "village", (862, 220)),
    ("leidico", "Leidico Tobon", "village", (254, 353)), ("vals", "Vals", "village", (461, 356)),
    ("andermatt", "Andermatt", "village", (815, 420)), ("tectica", "Tectica Toas", "village", (772, 425)),
    ("zemez", "Zemez", "village", (1023, 382)), ("lis", "Lis de Jeus", "village", (105, 532)),
    ("appermatt", "Appermatt", "village", (340, 566)), ("rastihou", "Rastihou", "village", (350, 580)),
    ("zernez", "Zernez", "village", (360, 556)), ("vale", "Vale", "village", (129, 700)),
    ("cuez", "Cuez", "village", (222, 681)), ("gstaad_n", "Gstaad", "village", (215, 832)),
    ("gstaad_s", "Gstaad", "village", (277, 910)), ("grimsel", "Grimsel", "village", (429, 823)),
    ("furke", "Furke", "pass", (525, 745)), ("oberalp_w", "Oberalp", "pass", (722, 706)),
    ("furka", "Furka", "pass", (864, 786)), ("oberalp_e", "Oberalp", "pass", (985, 770)),
    ("plueta", "Plueta", "village", (1152, 765)), ("biascs", "Biascs", "village", (509, 958)),
    ("zermatt", "Zermatt", "village", (355, 1125)), ("biontis", "Biontis", "village", (730, 1112)),
    ("servicio_este", "", "service", (1179, 1003)),
]
# map-only labels (IMAGE 3): lakes, the dam, tunnels, rivers, road numbers
LABELS = [
    ("Lako Söe", "lake", (1044, 525)), ("Davos See", "lake", (1212, 659)), ("Altiga Dam", "dam", (662, 592)),
    ("San Bernardino Tunnel", "tunnel", (922, 609)), ("San Zambruno Tess Tunne", "tunnel", (954, 968)),
    ("Gor Sotafiehe Tunnel", "tunnel", (720, 256)), ("Rhein", "river", (1004, 289)),
    ("Bündner Fluss", "river", (185, 380)), ("Tioine", "river", (1217, 1146)), ("Khine", "river", (105, 9)),
    ("41", "road", (505, 216)), ("87", "road", (571, 216)), ("A1", "road", (860, 235)), ("A1", "road", (922, 256)),
    ("A7", "road", (775, 344)), ("A2", "road", (840, 476)), ("9", "road", (1242, 150)),
]


def px_to_m(p):
    return (float(p[0]) * M_PER_PX, float(p[1]) * M_PER_PX)


# ------------------------------------------------------------------ masks
def load_masks(src):
    im1 = np.asarray(Image.open(os.path.join(src, "imagen1_relieve_color.png")).convert("RGB")).astype(np.float32)
    r2 = np.asarray(Image.open(os.path.join(src, "imagen2_carreteras.png")).convert("L")).astype(np.float32)
    th = r2 - ndi.grey_opening(r2, size=(5, 5))
    band = ndi.binary_closing((r2 > 235) & (th > 25), iterations=2)
    valley = r2 > 120
    R, G, B = im1[..., 0], im1[..., 1], im1[..., 2]
    hw = (R > 190) & (G > 40) & (G < 175) & (B < 90) & (R - G > 50)
    yl = (R > 190) & (G > 170) & (B < 110) & (R - B > 110)
    return im1, r2, band, valley, hw, yl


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
            corr = dist < max(30.0, 0.35 * math.hypot(a[0] - b[0], a[1] - b[1]))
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
    floor_s = ndi.gaussian_filter(hv, 35.0) / np.maximum(ndi.gaussian_filter(has.astype(float), 35.0), 1e-9)
    near_w = ndi.gaussian_filter(hv, 8.0) / np.maximum(ndi.gaussian_filter(has.astype(float), 8.0), 1e-9)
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
    vmask = valley | lakes
    # mountains: rise with the distance from the valley floor; higher where IMAGE 1 shows snow / rock
    R, G, B = im1[..., 0], im1[..., 1], im1[..., 2]
    lum = (R + G + B) / 3
    sat = (im1.max(-1) - im1.min(-1)) / (im1.max(-1) + 1)
    snow = ((lum > 185) & (sat < 0.2)).astype(np.float32)
    rock = ((lum > 70) & (lum <= 185) & (sat < 0.32) & ~(G > R + 12)).astype(np.float32)
    high = np.clip(ndi.gaussian_filter(snow * 1.0 + rock * 0.55, 14.0) * 1.6, 0.0, 1.0)
    d_val = ndi.distance_transform_edt(~vmask) * cell  # m from the valley floor
    amp = 700.0 + 1500.0 * high  # relief above the floor (m)
    relief = amp * (1.0 - np.exp(-d_val / 1100.0)) + 0.06 * d_val * np.exp(-d_val / 2500.0) * 0.0
    # gentle valley sides: a valley floor rises a little to its edge
    rise = np.where(vmask, np.minimum(ndi.distance_transform_edt(vmask), 30.0), 0.0)
    land = floor + relief
    # the floor of wide valleys is flat near its road, rising a few metres towards the slopes
    edge_d = ndi.distance_transform_edt(vmask) * cell
    land = np.where(vmask, floor + 0.03 * np.minimum(dist_road * cell, 400.0), land)
    land = ndi.gaussian_filter(land, 0.8)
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


# ------------------------------------------------------------------ land cover
CLASSES = ["sea", "lake_river", "snow", "urban", "rock", "beach", "mountain", "forest", "grassland", "fields", "no_data"]


def land_cover(im1, lakes, rivers, roads_mask, urban):
    R, G, B = im1[..., 0], im1[..., 1], im1[..., 2]
    lum = (R + G + B) / 3
    mx = im1.max(-1)
    sat = (mx - im1.min(-1)) / (mx + 1)
    lc = np.full(lum.shape, CLASSES.index("grassland"), np.uint8)
    green = (G > R + 8) & (G > B)
    lc[green & (lum < 95)] = CLASSES.index("forest")
    lc[green & (lum >= 95)] = CLASSES.index("grassland")
    lc[~green & (sat < 0.32) & (lum > 60) & (lum <= 185)] = CLASSES.index("rock")
    lc[~green & (lum <= 60)] = CLASSES.index("mountain")  # dark shaded slopes: alpine scrub
    lc[(lum > 185) & (sat < 0.2)] = CLASSES.index("snow")
    # under the roads and the drawn symbols: the class around them
    hide = roads_mask | (ndi.binary_dilation(urban, iterations=1))
    if hide.any():
        _, (iy, ix) = ndi.distance_transform_edt(hide, return_indices=True)
        lc = lc[iy, ix]
    # majority filter: remove salt and pepper of the painted texture
    out = lc.copy()
    votes = np.stack([ndi.uniform_filter((lc == c).astype(np.float32), 3) for c in range(len(CLASSES))])
    out = votes.argmax(0).astype(np.uint8)
    out[urban] = CLASSES.index("urban")
    out[lakes | rivers] = CLASSES.index("lake_river")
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


def main():
    src, out_dir, docs = sys.argv[1], sys.argv[2], sys.argv[3]
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(docs, exist_ok=True)
    im1, r2, band, valley, hw, yl = load_masks(src)
    H, W = band.shape
    assert (W, H) == (W_PX, H_PX)
    near = ndi.binary_dilation(band, iterations=1)
    cost = np.full((H, W), 40.0, np.float32)
    cost[valley] = 10.0
    cost[near] = 4.0
    cost[band] = 1.0
    cost[hw | yl] = 1.0
    roads = trace_roads(cost, band)
    nh, edges = node_heights(roads)
    road_profiles(roads, nh)
    # roads mask (what is painted on the images): roads, towns
    roads_mask = ndi.binary_dilation(band | hw | yl, iterations=1)
    R, G, B = im1[..., 0], im1[..., 1], im1[..., 2]
    red = (R > 170) & (G < 90) & (B < 90)
    grey_build = (np.abs(R - G) < 14) & (np.abs(G - B) < 14) & (R > 90) & (R < 200)
    urban = np.zeros((H, W), bool)
    for pid, name, kind, p in PLACES:
        rad = {"city": 26, "industrial": 22, "village": 8, "pass": 0, "service": 6}[kind]
        if rad:
            yy, xx = np.ogrid[:H, :W]
            urban |= ((xx - p[0]) ** 2 + (yy - p[1]) ** 2) < rad ** 2
    urban &= ndi.binary_dilation(red | grey_build, iterations=3) & valley
    lakes, rivers = water_masks(im1, valley)
    land, high, snow, rock, road_dist, floor = build_heights(im1, valley, roads, lakes, rivers)
    lks = lake_list(lakes, floor)
    # water surfaces: lakes at their level; rivers a little below their valley floor
    water_level = floor - 2.0
    lake_lab = np.zeros((H, W), np.int32)
    for L in lks:
        water_level[L["mask"]] = L["level_m"]
        lake_lab[L["mask"]] = L["id"]
    # each place far from a lake takes the level of the nearest lake / river cell
    wmask = lakes | rivers
    dw, (iy, ix) = ndi.distance_transform_edt(~wmask, return_indices=True)
    water_level = water_level[iy, ix]
    # signed distance to the water edge: rivers are ~24 m wide (the drawn line is 2-4 px)
    river_c = rivers & ~lakes
    d_lake = ndi.distance_transform_edt(~lakes) * M_PER_PX - ndi.distance_transform_edt(lakes) * M_PER_PX
    d_riv = ndi.distance_transform_edt(~river_c) * M_PER_PX - 12.0
    sdf = np.minimum(d_lake, d_riv)
    # land under the water and along it
    bank = np.maximum(land, water_level + 0.5 + 0.02 * np.maximum(sdf, 0))
    tb = np.clip((sdf - 120.0) / 260.0, 0.0, 1.0)
    land = np.where(sdf < 0, water_level - 3.0, bank * (1 - tb) + land * tb)
    # the dam of Altiga: across the lake's south outlet
    alt = min(lks, key=lambda L: (L["centre_px"][0] - 676) ** 2 + (L["centre_px"][1] - 548) ** 2)
    ys, xs = np.nonzero(alt["mask"])
    k = int(np.argmax(ys))
    dam_px = (float(xs[k]), float(ys[k]) + 1.5)
    dam = {"name": "Altiga Dam", "x": dam_px[0] * M_PER_PX, "z": dam_px[1] * M_PER_PX, "dir": [0.0, -1.0],
           "length_m": 300.0, "crest_m": alt["level_m"] + 6.0, "foot_m": alt["level_m"] - 40.0,
           "about": "gravity dam across Altiga's south outlet (IMAGE 3: Altiga Dam); dir points into the reservoir"}
    # the valley below the dam is lower than the reservoir
    yy, xx = np.ogrid[:H, :W]
    below = ((xx - dam_px[0]) ** 2 + (yy - dam_px[1] - 8) ** 2) < 9 ** 2
    land = np.where(below & ~alt["mask"], np.minimum(land, alt["level_m"] - 35.0), land)
    # tunnel ridges: rock cover over the tunnels
    ridges = []
    for road, name, a, b in TUNNELS:
        ma, mb = px_to_m(a), px_to_m(b)
        r = roads[road]
        ia = int(np.argmin([math.hypot(p[0] - a[0], p[1] - a[1]) for p in r["px"]]))
        ib = int(np.argmin([math.hypot(p[0] - b[0], p[1] - b[1]) for p in r["px"]]))
        top = float(max(r["h"][ia], r["h"][ib]) + 120.0)
        ridges.append({"road": road, "name": name, "top_m": top, "portals": [list(ma), list(mb)]})
        # raise the ground over the tunnel (a ridge across the road), the portals stay at road height
        seg = np.array(r["px"][min(ia, ib):max(ia, ib) + 1], np.float64)
        msk = np.zeros((H, W), bool)
        for x, y in seg[2:-2]:
            msk[int(y), int(x)] = True
        dd = ndi.distance_transform_edt(~msk) * M_PER_PX
        bump = top * np.exp(-(dd / 260.0) ** 2)
        land = np.maximum(land, np.where(dd < 900, bump + 0.0, -1e9))
    # ---------------------------------------------------------------- segments in metres
    node_ids = {}
    nodes_out = []
    for name in NODES:
        node_ids[name] = len(nodes_out)
        x, z = px_to_m(NODES[name])
        nodes_out.append({"id": len(nodes_out), "name": name, "x": round(x, 1), "z": round(z, 1), "h": round(nh[name], 1), "degree": 0})
    segments = []
    roads_out = []
    km = {"highway": 0.0, "main": 0.0, "secondary": 0.0, "rural": 0.0}
    tunnels_out = []
    for rid, name, cat, seq in ROADS:
        r = roads[rid]
        px = r["px"]
        items = sorted(r["node_at"].items(), key=lambda kv: kv[1])
        total = 0.0
        for q, ((na, ia), (nb, ib)) in enumerate(zip(items, items[1:])):
            part = smooth_px(px[ia:ib + 1], 3)
            part[0] = NODES[na]
            part[-1] = NODES[nb]
            m = part * M_PER_PX
            m, _ = resample(m, 8.0)
            m = rdp(m, 0.6)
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
                if min(np.min(np.hypot(*(m - ma).T)), np.min(np.hypot(*(m - mb).T))) < 260 and abs(db - da) > 50:
                    tl.append({"from_m": round(float(min(da, db)), 1), "to_m": round(float(max(da, db)), 1), "name": tname})
                    tunnels_out.append({"segment": sid, "name": tname, "length_m": round(float(abs(db - da)), 1)})
            spec = {"highway": (100, 80, 2), "main": (80, 70, 1), "secondary": (60, 50, 1), "rural": (40, 40, 1)}[cat]
            segments.append({"id": sid, "road": rid, "category": cat, "a": node_ids[na], "b": node_ids[nb],
                             "length_m": round(L, 1), "speed_kmh": spec[0], "truck_speed_kmh": spec[1],
                             "lanes_per_direction": spec[2], "direction": "both", "connects": [node_ids[na], node_ids[nb]],
                             "bridges_m": [], "tunnels": tl, "points": [[round(float(x), 1), round(float(y), 1)] for x, y in m]})
            nodes_out[node_ids[na]]["degree"] += 1
            nodes_out[node_ids[nb]]["degree"] += 1
        km[cat] += total / 1000.0
        roads_out.append({"id": rid, "name": name, "category": cat, "length_m": round(total, 1)})
    used = {n for s in segments for n in (s["a"], s["b"])}
    # ---------------------------------------------------------------- places
    places_out = []
    for pid, name, kind, p in PLACES:
        x, z = px_to_m(p)
        best = min(used, key=lambda i: (nodes_out[i]["x"] - x) ** 2 + (nodes_out[i]["z"] - z) ** 2)
        # the nearest point of any road (for the GPS: the route ends where the road passes the place)
        bd = 1e18
        bp = None
        for s in segments:
            pts = np.array(s["points"])
            d = np.hypot(pts[:, 0] - x, pts[:, 1] - z)
            k = int(np.argmin(d))
            if d[k] < bd:
                bd = float(d[k])
                bp = (s["id"], [float(pts[k][0]), float(pts[k][1])])
        places_out.append({"id": pid, "name": name, "region": "alpes", "kind": kind, "cargo": [], "image_px": list(p),
                           "x": round(x, 1), "z": round(z, 1), "node": best,
                           "node_distance_m": round(math.hypot(nodes_out[best]["x"] - x, nodes_out[best]["z"] - z), 1),
                           "road_segment": bp[0], "road_point": [round(bp[1][0], 1), round(bp[1][1], 1)],
                           "road_distance_m": round(bd, 1)})
    labels_out = [{"name": n, "kind": k, "x": round(px_to_m(p)[0], 1), "z": round(px_to_m(p)[1], 1), "image_px": list(p)} for n, k, p in LABELS]
    lc = land_cover(im1, lakes, rivers, roads_mask, urban)
    counts = {c: int((lc == i).sum()) for i, c in enumerate(CLASSES)}
    width_m, length_m = W * M_PER_PX, H * M_PER_PX
    world = {"width_m": width_m, "length_m": length_m, "area_km2": round(width_m * length_m / 1e6, 1),
             "axes": "X east (0 = west edge), Z south (0 = north edge), Y up; 1 unit = 1 m",
             "image_px": [W, H], "m_per_px": [M_PER_PX, M_PER_PX],
             "image_fit": {"mode": "isotropic", "m_per_px": M_PER_PX, "offset_m": [0.0, 0.0], "image_rect_m": [0.0, 0.0, width_m, length_m]},
             "sector_m": 2000.0, "sectors": [int(math.ceil(width_m / 2000.0)), int(math.ceil(length_m / 2000.0))]}
    mapdata = {
        "version": 1, "name": "Alpes suizos",
        "source_images": {"landscape": "source_originals/swiss_map/imagen1_relieve_color.png",
                          "roads": "source_originals/swiss_map/imagen2_carreteras.png",
                          "names": "source_originals/swiss_map/imagen3_nombres_leyenda.png"},
        "world": world,
        "categories": {"highway": {"speed": 100, "truck_speed": 80, "lanes": 2, "lane_w": 3.75, "surface": "asphalt", "divided": True},
                       "main": {"speed": 80, "truck_speed": 70, "lanes": 1, "lane_w": 3.5, "surface": "asphalt", "divided": False},
                       "secondary": {"speed": 60, "truck_speed": 50, "lanes": 1, "lane_w": 3.25, "surface": "asphalt", "divided": False},
                       "rural": {"speed": 40, "truck_speed": 40, "lanes": 1, "lane_w": 3.0, "surface": "asphalt", "divided": False}},
        "traced_km": {k: round(v, 2) for k, v in km.items()}, "traced_km_total": round(sum(km.values()), 2),
        "places": places_out, "labels": labels_out, "nodes": nodes_out, "roads": roads_out, "segments": segments,
        "tunnels": tunnels_out, "crossings": [], "components": 1,
        "lakes": [{k: v for k, v in L.items() if k != "mask"} | {"centre": [L["centre_px"][0] * M_PER_PX, L["centre_px"][1] * M_PER_PX]} for L in lks],
        "land_cover": {"cell_m": M_PER_PX, "size": [W, H], "classes": CLASSES, "cells_per_class": counts, "rows_rle": rle_rows(lc)},
    }
    with open(os.path.join(out_dir, "swiss_map.json"), "w") as f:
        json.dump(mapdata, f, ensure_ascii=False, separators=(",", ":"))
    res = max(lks, key=lambda L: -((L["centre_px"][0] - 676) ** 2 + (L["centre_px"][1] - 548) ** 2))
    terr = {
        "version": 1, "about": "Swiss Alps heights, modelled from IMAGE 1 (snow/rock), IMAGE 2 (valley floors, roads) and the road grades",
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
        "reservoir": {"name": "Altiga", "level_m": res["level_m"], "area_km2": res["area_km2"],
                      "centre": [res["centre_px"][0] * M_PER_PX, res["centre_px"][1] * M_PER_PX]},
        "dam": dam,
        "tunnel_ridges": ridges,
        "lakes": [{"level_m": L["level_m"], "centre": [L["centre_px"][0] * M_PER_PX, L["centre_px"][1] * M_PER_PX], "area_km2": L["area_km2"]} for L in lks],
    }
    with open(os.path.join(out_dir, "swiss_terrain.json"), "w") as f:
        json.dump(terr, f, separators=(",", ":"))
    # ---------------------------------------------------------------- pictures
    img1 = Image.open(os.path.join(src, "imagen1_relieve_color.png")).convert("RGB")
    # terrain colour: IMAGE 1's land cover, without its painted relief shading. IMAGE 1 is a bird's-eye
    # painting with the light and shadows of the relief drawn in; used as albedo, those shadows would
    # be lit again in 3D (dark blotches, washed-out slopes). So every pixel takes the colour of its
    # class (meadow, forest, alpine scrub, rock, snow), keeping IMAGE 1's own hue: the image colour
    # is scaled to the class's brightness and mixed with the class colour. The drawn roads, town
    # symbols and rivers are painted out with the class around them (the towns become meadow).
    bluish = (B > R + 40) & (B >= G - 10) & ~lakes  # the drawn rivers and streams (the 3D water is its own mesh)
    paint = ndi.binary_dilation(roads_mask | red | bluish | ndi.binary_dilation(urban, iterations=1), iterations=1)
    arr = np.asarray(img1).astype(np.float32)
    _, (iy, ix) = ndi.distance_transform_edt(paint, return_indices=True)
    cls_fill = lc[iy, ix]
    arr2 = np.where(paint[..., None], ndi.uniform_filter(arr[iy, ix], size=(5, 5, 1)), arr)
    pal = {"grassland": (104, 152, 44), "fields": (128, 160, 56), "forest": (40, 76, 30), "mountain": (84, 98, 52),
           "rock": (134, 128, 116), "snow": (236, 239, 244), "urban": (104, 152, 44), "lake_river": (74, 84, 62)}
    keep = {"grassland": 0.55, "fields": 0.55, "forest": 0.5, "mountain": 0.45, "rock": 0.35, "snow": 0.1, "urban": 0.55, "lake_river": 0.0}
    cls = np.where(paint & (lc != CLASSES.index("lake_river")), cls_fill, lc)
    cls[cls == CLASSES.index("urban")] = CLASSES.index("grassland")
    # the valley floors are meadows: grey there is the painted towns, yards and gravel, not rock
    cls[(cls == CLASSES.index("rock")) & ndi.binary_dilation(valley, iterations=2) & (land < 1400.0)] = CLASSES.index("grassland")
    # snow only where it is high enough (bright painted patches low down are rock or meadow)
    cls[(cls == CLASSES.index("snow")) & (land < 1500.0)] = CLASSES.index("rock")
    lum_img = ndi.uniform_filter(arr2.mean(-1), 3) + 1.0
    col = np.zeros_like(arr2)
    for name, c in pal.items():
        m = cls == CLASSES.index(name)
        if not m.any():
            continue
        c = np.array(c, np.float32)
        scaled = arr2[m] * (c.mean() / lum_img[m])[:, None]
        col[m] = c * (1 - keep[name]) + np.clip(scaled, 0, 255) * keep[name]
    # leftover red / orange town symbols: the meadow colour
    redish = (col[..., 0] > col[..., 1] + 10) & (cls != CLASSES.index("rock"))
    col[redish] = np.array(pal["grassland"], np.float32)
    col = ndi.uniform_filter(col, size=(3, 3, 1))
    Image.fromarray(col.clip(0, 255).astype(np.uint8)).save(os.path.join(out_dir, "terrain_color.png"))
    Image.open(os.path.join(src, "imagen3_nombres_leyenda.png")).convert("RGB").save(os.path.join(out_dir, "map_big.png"))
    ov = Image.open(os.path.join(src, "imagen2_carreteras.png")).convert("RGB")
    ov = Image.blend(ov, img1, 0.35)
    d = ImageDraw.Draw(ov)
    col = {"highway": (255, 40, 40), "main": (255, 220, 0), "secondary": (0, 230, 255), "rural": (255, 0, 255)}
    for s in segments:
        d.line([(x / M_PER_PX, z / M_PER_PX) for x, z in s["points"]], fill=col[s["category"]], width=2)
    for n in nodes_out:
        if n["id"] in used:
            d.ellipse([n["x"] / M_PER_PX - 2, n["z"] / M_PER_PX - 2, n["x"] / M_PER_PX + 2, n["z"] / M_PER_PX + 2], outline=(255, 255, 255))
    for p in places_out:
        d.text((p["x"] / M_PER_PX + 4, p["z"] / M_PER_PX - 6), p["name"], fill=(255, 255, 255))
    ov.save(os.path.join(docs, "trazado_carreteras.jpg"), quality=88)
    hm = (np.clip(land / 3400.0, 0, 1) * 255).astype(np.uint8)
    shade = np.clip(128 + 0.12 * (np.gradient(land, axis=1) - np.gradient(land, axis=0)), 0, 255)
    rgb = np.stack([hm * 0.7 + shade * 0.3] * 3, -1)
    rgb[sdf < 0] = [40, 90, 200]
    Image.fromarray(rgb.astype(np.uint8)).save(os.path.join(docs, "alturas.jpg"), quality=88)
    over = [(e[0], e[1]) for e in edges]
    print("roads %d, segments %d, nodes %d (used %d), km %s total %.1f" % (len(roads_out), len(segments), len(nodes_out), len(used), {k: round(v, 1) for k, v in km.items()}, sum(km.values())))
    print("heights: land %.0f..%.0f m, lakes %d %s" % (land.min(), land.max(), len(lks), [(round(L["centre_px"][0]), round(L["centre_px"][1]), round(L["level_m"])) for L in lks]))
    print("node heights changed:", {k: round(nh[k]) for k in NODE_H if abs(nh[k] - NODE_H[k]) > 20})
    print("tunnels", tunnels_out)
    print("land cover", counts)
    print("places far from a road:", [(p["name"], p["road_distance_m"]) for p in places_out if p["road_distance_m"] > 400])


if __name__ == "__main__":
    main()
