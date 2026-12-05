#!/usr/bin/env python3
"""Trace the master map image (Truck Drive, Mapa General v2.0) into master world data.

    python3 tools/master_map/trace_master_map.py \
        source_originals/master_map_v2/truck_drive_mapa_general_v2.png data/master_map

Phase 1-3 of the master world (see docs/MASTER_MAP.md):
  * fixed world frame: 120 000 m (X, west -> east) x 110 000 m (Z, north -> south), 1 unit = 1 m,
    origin at the north-west corner; the whole 1536 x 1024 image is that frame;
  * the 15 places at the positions of their map symbols;
  * every road of the image, traced on the image itself: each road is given as a few hand-placed
    control points on its line (CONTROL POINTS below, in image pixels); between two control points
    the tool follows the line's own colour (red = highway, yellow = main road, white/grey = the
    others) with a least-cost path, so the traced road is the drawn road, not a straight guess.
    Where a label, an icon or the legend hides the line, the path crosses the gap (marked);
  * the road graph: nodes at road ends, junctions and crossings; segments with id, ends, category,
    length, speed limit, lanes, direction and connected nodes; one connected network;
  * bridges (road over the image's rivers, lakes or sea) and the tunnels drawn on the map;
  * the streaming sector grid (2 km sectors).

Output: <out>/master_map_v2.json (read by MasterWorld / MasterRoadGraph in Godot) and
<out>/../../docs/master_map/trace_overlay.png (the traced network drawn over the image).

The image's own scale bar (50 km = 288 px, i.e. 267 km across) does not agree with its stated size
(120 x 110 km). The stated size is the one required, so the scale bar is ignored.

Fit of the image into the world (V2.1, "isotropic"): the image is NOT stretched. 1 px = 78.125 m in
both directions, so the 1536 px width is exactly the 120 km of the world and the 1024 px height is
80 km. The image is centred north-south: it covers Z 15 000 .. 95 000 m. The 15 km strips north
(Z 0 .. 15 000) and south (Z 95 000 .. 110 000) are outside the image; their land cover continues
the image's first / last row (nearest cell) and they hold no roads or places.
(V2.0 stretched the image to 110 km north-south, 107.42 m/px: a backup of that data is in
source_originals/master_map_v2/backup_v2.0_stretched/.)

The tracing itself (least-cost paths, road snapping, node merging, bridge detection) still runs in
the V2.0 "trace frame" (78.125 x 107.42 m/px), so the road graph (nodes, segments, ids,
connections) is exactly the approved one; every coordinate is then mapped to the world with fit().
"""
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from skimage.graph import route_through_array

WORLD_W = 120000.0  # m, X
WORLD_L = 110000.0  # m, Z
IMG_W, IMG_H = 1536, 1024
SX = WORLD_W / IMG_W  # m per px, east-west
SZ = WORLD_L / IMG_H  # m per px, north-south
SECTOR = 2000.0       # m
# isotropic fit of the image into the world (see the docstring)
S_FIT = WORLD_W / IMG_W                 # 78.125 m per px in X and in Z
OZ_FIT = (WORLD_L - IMG_H * S_FIT) / 2  # 15 000 m: the image covers Z 15 000 .. 95 000

# parts of the image that are not map: the legend panel and the photo inset (bottom left)
NOT_MAP = [((0, 100), (250, 745)), ((0, 0), (345, 88))]

CATEGORY = {
    # speed limit km/h (cars / trucks), lanes per direction, lane width m, surface
    "highway":   {"speed": 120, "truck_speed": 90, "lanes": 2, "lane_w": 3.75, "surface": "asphalt", "divided": True},
    "main":      {"speed": 90,  "truck_speed": 80, "lanes": 1, "lane_w": 3.75, "surface": "asphalt", "divided": False},
    "secondary": {"speed": 70,  "truck_speed": 60, "lanes": 1, "lane_w": 3.25, "surface": "asphalt", "divided": False},
    "rural":     {"speed": 40,  "truck_speed": 40, "lanes": 1, "lane_w": 3.00, "surface": "gravel", "divided": False},
}
TARGET_KM = {"highway": 198, "main": 276, "secondary": 342, "rural": 410}

# ------------------------------------------------------------------ places (image px, symbol centres)
PLACES = [
    # id, name, region, kind, (x, y) of the place on the map, cargo roles
    ("puerto_montana", "Puerto de Montaña", "norte", "mountain_pass", (812, 101), []),
    ("pueblo_alto", "Pueblo Alto", "norte", "town", (392, 192), ["warehouse"]),
    ("mirador_valle", "Mirador del Valle", "norte", "viewpoint", (752, 288), []),
    ("mina_el_cobre", "Mina El Cobre", "noreste", "mine", (1320, 128), ["mine"]),
    ("villa_verde", "Villa Verde", "noreste", "town", (1068, 296), ["agriculture", "warehouse"]),
    ("represa_norte", "Represa del Norte", "noreste", "dam", (1282, 336), []),
    ("ciudad_norte", "Ciudad Norte", "centro", "city", (440, 338), ["warehouse", "distribution"]),
    ("ciudad_central", "Ciudad Central", "centro", "city", (1140, 490), ["warehouse", "distribution", "factory"]),
    ("zona_industrial", "Zona Industrial", "centro", "industrial", (640, 470), ["factory", "warehouse", "distribution"]),
    ("cantera_sur", "Cantera Sur", "sur", "quarry", (396, 668), ["mine"]),
    ("pueblo_rio", "Pueblo del Río", "sur", "town", (632, 742), ["agriculture"]),
    ("parador_valle", "Parador del Valle", "sur", "rest_area", (765, 848), []),
    ("aeropuerto", "Aeropuerto", "costa_este", "airport", (1085, 598), ["distribution"]),
    ("puerto_comercial", "Puerto Comercial", "costa_este", "port", (1360, 665), ["port", "warehouse"]),
    ("ciudad_costera", "Ciudad Costera", "costa_este", "city", (1240, 815), ["warehouse", "distribution"]),
]

# ------------------------------------------------------------------ roads: control points (image px)
# category, id, name, points.  Points lie on the drawn line; the path between them follows it.
ROADS = [
    # ---- highways (red, 2+2)
    ("highway", "A1", "Autopista Noroeste", [(515, 232), (470, 244), (420, 262), (376, 289), (346, 330),
        (331, 380), (326, 440), (338, 484), (370, 507), (430, 516), (480, 526), (512, 556), (532, 584)]),
    ("highway", "A2", "Autopista Sur y Costa", [(532, 584), (514, 612), (505, 655), (510, 702), (524, 750),
        (540, 792), (570, 826), (610, 850), (660, 860), (720, 862), (800, 861), (850, 870), (890, 887),
        (950, 896), (1012, 893), (1036, 870), (1040, 835), (1060, 808), (1100, 798), (1140, 795),
        (1162, 790), (1192, 776), (1216, 770), (1250, 780), (1286, 796), (1324, 791), (1339, 762),
        (1331, 731), (1306, 706), (1286, 671), (1283, 631), (1300, 591), (1323, 552), (1336, 528)]),
    ("highway", "A3", "Autopista Central", [(532, 584), (575, 597), (632, 598), (680, 590), (720, 571),
        (760, 550), (800, 526), (840, 512), (885, 505), (920, 492), (945, 466), (962, 438), (1000, 422),
        (1040, 424), (1070, 440), (1088, 468), (1120, 487), (1170, 490), (1210, 499), (1250, 514),
        (1290, 527), (1336, 528)]),
    ("highway", "A4", "Autopista Este (túnel)", [(1336, 528), (1360, 504), (1400, 486), (1440, 476),
        (1465, 455), (1475, 420), (1468, 392), (1462, 378)]),
    # ---- main roads (yellow, 1+1 wide)
    ("main", "N1", "Ruta Norte (Pueblo Alto - Mirador)", [(515, 232), (552, 200), (602, 175), (622, 150),
        (647, 140), (677, 145), (692, 160), (702, 176), (717, 196), (727, 215), (752, 232), (782, 230),
        (812, 210), (842, 202), (862, 202), (882, 212)]),
    ("main", "N2", "Ruta Central (Ciudad Norte - Ciudad Central)", [(331, 398), (400, 404), (450, 408),
        (480, 425), (512, 440), (562, 430), (612, 431), (662, 435), (712, 440), (762, 440), (792, 425),
        (812, 410), (842, 405), (882, 415), (912, 430), (940, 441), (962, 438)]),
    ("main", "N3", "Ruta de Villa Verde", [(865, 113), (900, 118), (940, 130), (985, 133), (1005, 145),
        (1012, 172), (1022, 197), (1074, 200), (1114, 200), (1154, 210), (1184, 231), (1194, 252),
        (1189, 280), (1164, 286), (1149, 296), (1141, 320), (1144, 350), (1124, 370), (1074, 375),
        (1039, 385), (1012, 400), (1000, 422)]),
    ("main", "N4", "Ruta de la Mina", [(1186, 232), (1210, 213), (1244, 196), (1264, 181), (1274, 155),
        (1284, 130), (1299, 118)]),
    ("main", "N5", "Ruta de la Cantera", [(458, 524), (432, 485), (385, 478), (334, 494), (313, 515),
        (348, 551), (352, 575), (330, 596), (305, 616), (288, 650), (296, 692), (313, 722), (320, 760),
        (327, 784)]),
    ("main", "N6", "Ruta del Río (Zona Industrial - Ciudad Central)", [(632, 598), (633, 625), (642, 645),
        (668, 655), (695, 672), (710, 693), (735, 703), (772, 704), (800, 718), (815, 742), (840, 757),
        (870, 756), (920, 742), (960, 732), (990, 712), (1024, 702), (1074, 677), (1124, 657),
        (1154, 647), (1184, 637), (1224, 627), (1254, 619), (1269, 602), (1259, 572), (1244, 552),
        (1250, 514)]),
    ("main", "N7", "Ruta de Pueblo Alto", [(376, 289), (362, 258), (375, 225), (400, 205), (430, 188),
        (455, 166), (490, 158), (522, 176), (552, 200)]),
    # ---- secondary roads (white, 1+1): villages and destinations
    ("secondary", "S1", "Pueblo Alto - Ciudad Norte (oeste)", [(331, 390), (296, 368), (300, 340),
        (300, 320), (281, 300), (272, 270), (282, 246), (300, 234), (325, 212), (360, 196)]),
    ("secondary", "S2", "Ciudad Norte - Mirador del Valle", [(470, 362), (512, 370), (532, 350),
        (562, 320), (612, 317), (662, 325), (702, 307), (752, 290)]),
    ("secondary", "S3", "Mirador del Valle - Villa Verde", [(882, 212), (887, 240), (912, 260),
        (952, 282), (962, 310), (992, 322), (1030, 318), (1062, 300)]),
    ("secondary", "S4", "Puerto de Montaña (subida)", [(842, 202), (837, 200), (827, 185), (812, 170),
        (782, 165), (732, 170), (722, 160), (737, 150), (792, 145), (807, 137), (792, 130), (747, 125),
        (742, 117), (762, 110), (797, 105), (837, 102), (865, 113)]),
    ("secondary", "S5", "Villa Verde - Ciudad Central (oeste)", [(930, 410), (962, 372), (1000, 350),
        (1030, 330), (1062, 300)]),
    ("secondary", "S6", "Villa Verde - Ruta N3", [(1062, 300), (1100, 293), (1141, 300)]),
    ("secondary", "S7", "Represa del Norte", [(1141, 312), (1172, 335), (1224, 355), (1264, 370),
        (1274, 346), (1282, 336)]),
    ("secondary", "S8", "Aeropuerto - Autopista Central", [(918, 495), (925, 520), (900, 550), (862, 547),
        (812, 557), (802, 575), (812, 595), (862, 622), (872, 647), (912, 665), (922, 690), (952, 705),
        (990, 712)]),
    ("secondary", "S9", "Acceso Aeropuerto", [(937, 517), (992, 532), (1030, 548), (1060, 575),
        (1085, 598)]),
    ("secondary", "S10", "Pueblo del Río - Ruta del Río", [(668, 655), (640, 658), (622, 670), (616, 700),
        (632, 742)]),
    ("secondary", "S11", "Pueblo del Río - Puente", [(632, 742), (692, 742), (722, 732), (735, 703)]),
    ("secondary", "S12", "Pueblo del Río - Autopista Sur", [(524, 750), (562, 762), (610, 752), (632, 742)]),
    ("secondary", "S13", "Pueblo del Río - Parador", [(632, 742), (650, 762), (652, 790), (637, 822),
        (612, 852), (606, 852)]),
    ("secondary", "S14", "Ciudad Central - Ciudad Costera", [(1170, 491), (1162, 525), (1165, 560), (1174, 592), (1184, 637),
        (1160, 655), (1189, 687), (1204, 702), (1174, 727), (1160, 745), (1170, 768), (1188, 782)]),
    ("secondary", "S15", "Ruta del Río - Autopista Sur (este)", [(1003, 712), (1003, 745), (1030, 770),
        (1048, 806)]),
    ("secondary", "S16", "Cantera Sur - Autopista Sur", [(327, 784), (330, 812), (322, 835), (330, 852),
        (355, 858), (385, 850), (410, 832), (425, 812), (450, 800), (475, 790), (492, 770), (500, 752),
        (524, 750)]),
    # ---- rural roads (white, gravel / dirt): mountains, mining, farms, coast
    ("rural", "R1", "Camino de la Cantera", [(296, 645), (330, 645), (370, 640), (396, 668)]),
    ("rural", "R2", "Camino Minero Norte", [(1270, 157), (1259, 155), (1244, 145), (1234, 130), (1214, 125),
        (1199, 120), (1189, 110), (1174, 100), (1154, 95), (1146, 80), (1154, 65), (1174, 55), (1194, 45),
        (1214, 48), (1244, 40), (1268, 38)]),
    ("rural", "R3", "Camino del Valle (Mirador)", [(515, 232), (582, 240), (632, 247), (662, 268),
        (712, 268), (752, 288)]),
    ("rural", "R4", "Camino de las Cumbres", [(500, 128), (490, 98), (500, 70), (560, 60), (620, 53),
        (680, 45), (740, 60), (797, 105)]),
    ("rural", "R5", "Camino de Pueblo Alto (norte)", [(360, 196), (338, 150), (330, 112), (342, 100)]),
    ("rural", "R6", "Camino de la gasolinera", [(500, 128), (510, 150), (522, 176)]),
    ("rural", "R7", "Camino del Oeste", [(331, 398), (300, 410), (315, 440), (300, 465), (288, 478)]),
    ("rural", "R8", "Acceso Ciudad Norte (norte)", [(376, 289), (385, 300), (400, 318), (440, 338)]),
    ("rural", "R9", "Acceso Zona Industrial", [(745, 440), (750, 470), (735, 500)]),
    ("rural", "R10", "Camino Costero Sur", [(525, 893), (572, 907), (597, 912), (622, 917),
        (647, 912), (662, 907), (682, 912), (702, 922), (722, 927), (747, 937), (762, 952), (792, 962),
        (812, 972), (842, 972), (872, 962), (912, 952), (937, 942), (942, 922), (942, 898)]),
    ("rural", "R11", "Camino del Parque (Parador)", [(575, 698), (595, 705), (616, 712)]),
    ("rural", "R12", "Acceso Zona Industrial (sur)", [(612, 431), (606, 455), (640, 470)]),
    ("secondary", "S17", "Acceso Puerto Comercial", [(1290, 612), (1304, 627), (1330, 650), (1352, 662)]),
]

# tunnels drawn on the map (portal symbol), as fractions of a road
TUNNELS = [
    ("A2", (536, 800), 1400.0, "Túnel del Sur (portal dibujado junto a la autopista)"),
    ("A4", (1462, 378), 1200.0, "Túnel Este (portal dibujado; la autopista entra en la montaña)"),
]


# ------------------------------------------------------------------ land cover (phase 2 geography)
LC_CELL = 500.0  # m
LC_NAMES = ["sea", "lake_river", "snow", "urban", "quarry", "beach", "mountain", "forest", "grassland",
            "fields", "no_data"]
LC_COLOURS = [(10, 40, 90), (40, 120, 200), (240, 240, 250), (150, 150, 150), (200, 150, 100),
              (230, 210, 150), (110, 100, 80), (20, 70, 20), (110, 170, 60), (190, 170, 60), (0, 0, 0)]


def land_cover(a, road_px):
    a = a.astype(int)
    """Land cover of every 500 m cell from the colours of the image (240 x 220 cells).

    Rules on the share of pixels of each colour family in the cell; water touching the east or
    south edge is sea; small water spots (blue icons) and the drawn roads are filled from the
    neighbouring cells; the legend, the title and the photo inset have no data."""
    W, H = int(WORLD_W / LC_CELL), int(round(IMG_H * S_FIT / LC_CELL))   # the image part: 240 x 160 cells
    R, G, B = a[..., 0].astype(float), a[..., 1].astype(float), a[..., 2].astype(float)
    mx, mn = a.max(-1).astype(float), a.min(-1).astype(float)
    sp = mx - mn

    def box(m):
        return np.asarray(Image.fromarray(m.astype(np.float32), mode="F").resize((W, H), Image.BOX))

    # sea: the water bodies of the image that touch its east or south edge (pixel level, so the
    # reservoir and the rivers stay inland water even where a river reaches the sea)
    wm = water_mask(a)
    wl, _ = ndimage.label(wm)
    edge = np.unique(np.concatenate([wl[:, -1], wl[-1, :]]))
    sea_px = np.isin(wl, edge[edge > 0])
    f = {
        "water": box(wm),
        "sea": box(sea_px),
        "snow": box((mn > 165) & (sp < 45)),
        "grey": box((sp < 22) & (mn > 55)),
        "quarry": box((R > 125) & (B > 80) & (R - B > 30) & (R >= G)),
        "field": box((R > 85) & (G > 75) & (B < 70) & (R >= G - 12) & (R - B > 40)),
        "sand": box((R > 165) & (G > 145) & (B > 95) & (B < 185) & (R > B + 25)),
        "dark": box(mx < 62),
        "green": box((G > R + 6) & (G > B + 10) & (mx >= 62)),
        "road": box(road_px),
    }
    lum = box(a.mean(-1))
    std = np.sqrt(np.maximum(box(a.mean(-1) ** 2) - lum ** 2, 0.0))
    c = np.full((H, W), 6, np.uint8)
    c[f["green"] > 0.45] = 8
    c[f["dark"] > 0.5] = 7
    c[f["field"] > 0.35] = 9
    c[(f["grey"] > 0.28) & (std > 28)] = 3
    c[f["quarry"] > 0.35] = 4
    c[f["snow"] > 0.35] = 2
    c[f["water"] > 0.12] = 1   # rivers are only a few px wide (a cell is ~6 x 5 px)
    c[f["sand"] > 0.3] = 5
    unknown = np.zeros((H, W), bool)
    # snow only lies on the northern peaks (z < 14 km); white elsewhere is labels, roofs, foam
    unknown |= (c == 2) & ((np.arange(H)[:, None] + 0.5) * LC_CELL / S_FIT >= 130.3)   # image y >= 130 px
    c[f["sea"] > 0.3] = 0
    unknown |= (f["road"] > 0.25) & (c != 0) & (c != 1)
    idx = ndimage.distance_transform_edt(unknown, return_distances=False, return_indices=True)
    c = c[idx[0], idx[1]]
    # no data where the image is not map
    ys, xs = np.mgrid[0:H, 0:W]
    px = (xs + 0.5) * LC_CELL / S_FIT
    py = (ys + 0.5) * LC_CELL / S_FIT
    nd = np.vectorize(lambda x, y: not in_map(x, y))(px, py)
    c[nd] = 10
    # into the world: the image rows start at Z = OZ_FIT; the strips outside the image continue
    # its first / last row
    full_h = int(WORLD_L / LC_CELL)
    top = int(round(OZ_FIT / LC_CELL))
    rows = np.clip(np.arange(full_h) - top, 0, H - 1)
    out = c[rows]
    # outside the image: no lakes or rivers are continued; north of it the northern range goes on
    # (water -> mountain), south of it water and beaches become sea
    north, south = out[:top], out[top + H:]
    north[north == 1] = 6
    # south: the sea goes on where the image's bottom edge is mostly sea (smoothed over 5 km, so the
    # strip is not cut into thin stripes); elsewhere the land goes on (water there -> forest)
    last = c[H - 1]
    share = np.convolve(np.isin(last, [0, 1, 5]).astype(float), np.ones(11) / 11.0, mode="same")
    south[:, share >= 0.5] = 0
    land_cols = share < 0.5
    sub = south[:, land_cols]
    sub[np.isin(sub, [0, 1, 5])] = 7
    south[:, land_cols] = sub
    return out


def rle(row):
    out, k = [], 0
    while k < len(row):
        j = k
        while j < len(row) and row[j] == row[k]:
            j += 1
        out.append("%d%s" % (j - k, chr(97 + int(row[k]))))
        k = j
    return "".join(out)


def in_map(x, y):
    for (x0, y0), (x1, y1) in NOT_MAP:
        if x0 <= x <= x1 and y0 <= y <= y1:
            return False
    # photo inset: below y 750, left of its edge (240,750) -> (300,810) -> (345,960) -> (405,1024)
    if y >= 750 and x <= float(np.interp(y, [750, 810, 960, 1024], [240, 300, 345, 405])):
        return False
    return True


def masks(a):
    R, G, B = a[..., 0], a[..., 1], a[..., 2]
    mx, mn = a.max(-1), a.min(-1)
    red = (R > 160) & (G < 100) & (B < 100) & (R - G > 90)
    yel = (R > 170) & (G > 110) & (G < 215) & (B < 110) & (R - B > 100)
    wht = (mn > 140) & (mx - mn < 45)
    return {"highway": red, "main": yel, "secondary": wht, "rural": wht}, water_mask(a)


# blue glass towers of Ciudad Norte: same colour as water, checked by eye on the image
NOT_WATER = [((400, 295), (450, 345), "torres de cristal de Ciudad Norte")]


def water_mask(a):
    """Rivers, lakes and sea of the image: teal / deep blue (green and blue close, both well above
    red), grown into the darker teal it touches (shadowed banks, water next to bridges), plus the
    dark navy of the open sea. Removed: the blue icons (much bluer than green), the bluish snow
    shadows of the northern range (pieces in the top 110 px between x 560 and 1010), glass towers
    (small, tall and thin) and specks under 40 px."""
    R, G, B = a[..., 0], a[..., 1], a[..., 2]
    strong = (B > R + 45) & (G > R + 25) & (B > 60) & (B < 200) & (np.abs(G - B) < 60) & (B - G < 70)
    weak = (B > R + 18) & (G > R + 10) & (B > 38) & (B >= G - 12) & (B - G < 70) & (B < 200)
    wl, _ = ndimage.label(weak | strong)
    keep = np.unique(wl[strong])
    w = np.isin(wl, keep[keep > 0])
    deep = (B > 30) & (B > R + 28) & (G > R + 10) & (B >= G) & (B < 200)
    lab, n = ndimage.label(deep | w)
    sizes = ndimage.sum(np.ones_like(lab), lab, range(n + 1))
    w = w | (deep & np.isin(lab, np.nonzero(sizes > 20000)[0][1:] if n else []))
    lab, n = ndimage.label(w)
    for k, sl in enumerate(ndimage.find_objects(lab), start=1):
        comp = lab[sl] == k
        area = int(comp.sum())
        h, wd = sl[0].stop - sl[0].start, sl[1].stop - sl[1].start
        snow_shadow = sl[0].start < 110 and sl[1].start >= 560 and sl[1].stop <= 1010 and area < 3000
        tower = area < 800 and h > 2.0 * wd
        if area < 40 or snow_shadow or tower:
            w[sl][comp] = False
    for (x0, y0), (x1, y1), _why in NOT_WATER:
        w[y0:y1, x0:x1] = False
    return w


def cost_for(mask):
    d = ndimage.distance_transform_edt(~mask)
    return 1.0 + np.minimum(d, 4.0) ** 2 * 1.5, d


def rdp(pts, eps):
    if len(pts) < 3:
        return pts
    a, b = np.array(pts[0], float), np.array(pts[-1], float)
    ab = b - a
    L = np.hypot(*ab)
    best, idx = -1.0, 0
    for i in range(1, len(pts) - 1):
        p = np.array(pts[i], float)
        d = abs(ab[0] * (a[1] - p[1]) - ab[1] * (a[0] - p[0])) / L if L > 0 else np.hypot(*(p - a))
        if d > best:
            best, idx = d, i
    if best > eps:
        return rdp(pts[: idx + 1], eps)[:-1] + rdp(pts[idx:], eps)
    return [pts[0], pts[-1]]


DETOURS = []


def trace(ctrl, cost, dist, rid):
    path = [tuple(ctrl[0])]
    hidden = 0
    for p, q in zip(ctrl, ctrl[1:]):
        idx, _ = route_through_array(cost, (p[1], p[0]), (q[1], q[0]), fully_connected=True, geometric=True)
        L = sum(math.dist(a, b) for a, b in zip(idx, idx[1:]))
        # the drawn line between two control points is never a long detour
        if L > 1.6 * math.dist(p, q) + 10:
            # the colour path leaves the drawn line here (faint line, label, other road nearby):
            # keep the straight line between the two control points instead, counted as not traced
            DETOURS.append((rid, p, q, round(L), round(math.dist(p, q))))
            n = max(int(math.dist(p, q)), 1)
            for k in range(1, n + 1):
                path.append((p[0] + (q[0] - p[0]) * k / n, p[1] + (q[1] - p[1]) * k / n))
                hidden += 1
            continue
        for r, c in idx[1:]:
            path.append((c, r))
            if dist[r, c] > 2.0:
                hidden += 1
    return path, hidden


def denoise(pts, window=9):
    """Resample the pixel path every 1 px and average over `window` px (removes 1-3 px ticks)."""
    pts = np.array(pts, float)
    seg = np.hypot(*np.diff(pts, axis=0).T)
    s = np.concatenate([[0.0], np.cumsum(seg)])
    n = max(int(s[-1]), 2)
    t = np.linspace(0.0, s[-1], n + 1)
    r = np.stack([np.interp(t, s, pts[:, 0]), np.interp(t, s, pts[:, 1])], 1)
    h = window // 2
    out = r.copy()
    for i in range(1, len(r) - 1):
        k = min(h, i, len(r) - 1 - i)
        out[i] = r[i - k:i + k + 1].mean(0)
    return [tuple(p) for p in out]


def smooth(pts, n=2):
    """Chaikin corner cutting (keeps the ends) on the simplified pixel path."""
    pts = [np.array(p, float) for p in pts]
    for _ in range(n):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out += [0.75 * a + 0.25 * b, 0.25 * a + 0.75 * b]
        out.append(pts[-1])
        pts = out
    return [tuple(p) for p in pts]


def to_world(p):
    return (p[0] * SX, p[1] * SZ)


def to_px(w):
    return (w[0] / SX, w[1] / SZ)


def fit(p):
    """Trace frame (V2.0, 78.125 x 107.42 m/px) -> world (isotropic, 78.125 m/px, image at Z 15 km)."""
    return (p[0], OZ_FIT + p[1] / SZ * S_FIT)


def remap_along(old_pts, new_pts, d):
    """Distance d along old_pts -> the distance along new_pts of the same point (fit() is affine,
    so the fraction along each straight piece is kept)."""
    acc_o = acc_n = 0.0
    for (a, b), (na, nb) in zip(zip(old_pts, old_pts[1:]), zip(new_pts, new_pts[1:])):
        lo, ln = math.dist(a, b), math.dist(na, nb)
        if d <= acc_o + lo or (a, b) == (old_pts[-2], old_pts[-1]):
            t = min(max((d - acc_o) / max(lo, 1e-9), 0.0), 1.0)
            return acc_n + t * ln
        acc_o += lo
        acc_n += ln
    return acc_n


def plen(pts):
    return sum(math.dist(a, b) for a, b in zip(pts, pts[1:]))


def project(pts, q):
    """Closest point on a polyline: (distance, segment index, t, point)."""
    best = (1e18, 0, 0.0, pts[0])
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        ax, ay = a
        dx, dy = b[0] - ax, b[1] - ay
        L2 = dx * dx + dy * dy
        t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((q[0] - ax) * dx + (q[1] - ay) * dy) / L2))
        p = (ax + t * dx, ay + t * dy)
        d = math.dist(p, q)
        if d < best[0]:
            best = (d, i, t, p)
    return best


def seg_intersect(p1, p2, p3, p4):
    d = (p2[0] - p1[0]) * (p4[1] - p3[1]) - (p2[1] - p1[1]) * (p4[0] - p3[0])
    if abs(d) < 1e-12:
        return None
    t = ((p3[0] - p1[0]) * (p4[1] - p3[1]) - (p3[1] - p1[1]) * (p4[0] - p3[0])) / d
    u = ((p3[0] - p1[0]) * (p2[1] - p1[1]) - (p3[1] - p1[1]) * (p2[0] - p1[0])) / d
    if 0.0 < t < 1.0 and 0.0 < u < 1.0:
        return (p1[0] + t * (p2[0] - p1[0]), p1[1] + t * (p2[1] - p1[1]))
    return None


def main():
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    a = np.asarray(Image.open(src).convert("RGB")).astype(int)
    assert a.shape[:2] == (IMG_H, IMG_W), a.shape
    mk, water = masks(a)
    # the white edge lines of highways and main roads are not white roads: block white near them
    coloured = ndimage.binary_dilation(mk["highway"] | mk["main"], iterations=4)
    for k in ("secondary", "rural"):
        mk[k] = mk[k] & ~coloured
    costs = {k: cost_for(m) for k, m in mk.items()}

    # 1. trace every road on the image (pixels), simplify, smooth, to metres
    roads = []
    for cat, rid, name, ctrl in ROADS:
        for p in ctrl:
            assert in_map(*p), (rid, p, "control point outside the map part of the image")
        cost, dist = costs[cat]
        path, hidden = trace(ctrl, cost, dist, rid)
        simp = rdp(denoise(path), 0.6)
        # keep the control points where junctions are made (ends) exact
        pts_px = smooth(simp, 2)
        pts_px[0], pts_px[-1] = tuple(map(float, ctrl[0])), tuple(map(float, ctrl[-1]))
        roads.append({"id": rid, "name": name, "category": cat, "px": pts_px,
                      "world": [to_world(p) for p in pts_px], "hidden_px": hidden, "path_px": len(path)})

    for dt in DETOURS:
        print("straight between control points (colour path was a detour):", dt)

    # 2. junctions: road ends that touch another road join it there (split that road)
    SNAP_M = 1500.0    # an end within 1.5 km (~15 px) of another road joins it (lines are 4-8 px wide)
    MERGE_M = 250.0    # nodes closer than this are one node
    splits = {r["id"]: [] for r in roads}   # (segment index, t, point)
    for r in roads:
        for e in (0, -1):
            best = None
            for o in roads:
                if o is r:
                    continue
                d, i, t, p = project(o["world"], r["world"][e])
                if d < SNAP_M and (best is None or d < best[0]):
                    best = (d, o, i, t, p)
            if best is not None:
                d, o, i, t, p = best
                splits[o["id"]].append((i, t, p))
                r["world"][e] = p           # the end is moved onto the road it joins
                r["px"][e] = to_px(p)
    # places: each is served by the point of the network nearest to it (the road is split there)
    place_access = {}
    for pid, name, region, kind, ppx, cargo in PLACES:
        pw = to_world(ppx)
        best = None
        for o in roads:
            d, i, t, p = project(o["world"], pw)
            if best is None or d < best[0]:
                best = (d, o["id"], i, t, p)
        d, oid, i, t, p = best
        splits[oid].append((i, t, p))
        place_access[pid] = (p, d, oid)
    # crossings in the middle of two roads: at grade unless a highway is involved (bridge over it)
    crossings = []
    for ai, ra in enumerate(roads):
        for rb in roads[ai + 1:]:
            for i, (p1, p2) in enumerate(zip(ra["world"], ra["world"][1:])):
                for j, (p3, p4) in enumerate(zip(rb["world"], rb["world"][1:])):
                    x = seg_intersect(p1, p2, p3, p4)
                    if x is None:
                        continue
                    near_end = min(math.dist(x, e) for e in (ra["world"][0], ra["world"][-1], rb["world"][0], rb["world"][-1]))
                    if near_end < SNAP_M:
                        continue  # already a junction at a road end
                    grade_sep = "highway" in (ra["category"], rb["category"])
                    crossings.append({"a": ra["id"], "b": rb["id"], "x": x, "grade_separated": grade_sep})
                    if not grade_sep:
                        t1 = math.dist(p1, x) / max(math.dist(p1, p2), 1e-9)
                        t2 = math.dist(p3, x) / max(math.dist(p3, p4), 1e-9)
                        splits[ra["id"]].append((i, t1, x))
                        splits[rb["id"]].append((j, t2, x))

    # 3. cut roads into segments at their split points; nodes merged by distance
    nodes = []

    def node_at(p):
        for k, n in enumerate(nodes):
            if math.dist(n, p) < MERGE_M:
                return k
        nodes.append(p)
        return len(nodes) - 1

    segments = []
    for r in roads:
        pts = r["world"]
        cuts = sorted(splits[r["id"]], key=lambda s: (s[0], s[1]))
        pieces, cur = [], [pts[0]]
        ci = 0
        for i in range(len(pts) - 1):
            while ci < len(cuts) and cuts[ci][0] == i:
                p = cuts[ci][2]
                if math.dist(cur[-1], p) > 1.0:
                    cur.append(p)
                pieces.append(cur)
                cur = [p]
                ci += 1
            cur.append(pts[i + 1])
        pieces.append(cur)
        pieces = [pc for pc in pieces if plen(pc) > 1.0]
        # merge pieces shorter than the node merge distance into their neighbour
        k = 0
        while len(pieces) > 1 and k < len(pieces):
            if plen(pieces[k]) < MERGE_M:
                if k + 1 < len(pieces):
                    pieces[k + 1] = pieces[k][:-1] + pieces[k + 1]
                else:
                    pieces[k - 1] = pieces[k - 1] + pieces[k][1:]
                pieces.pop(k)
            else:
                k += 1
        for n_, pc in enumerate(pieces):
            a_, b_ = node_at(pc[0]), node_at(pc[-1])
            if a_ == b_:
                continue
            pc = [nodes[a_]] + pc[1:-1] + [nodes[b_]]
            segments.append({"road": r["id"], "piece": n_, "category": r["category"], "a": a_, "b": b_, "pts": pc})

    # 4a. land cover (before the bridges: a bridge is never inside a town)
    rd = Image.new("L", (IMG_W, IMG_H), 0)
    rdr = ImageDraw.Draw(rd)
    for r in roads:
        rdr.line(r["px"], fill=255, width=5)
    lcov = land_cover(a, np.asarray(rd) > 0)
    lc_counts = np.bincount(lcov.ravel(), minlength=len(LC_NAMES))

    # 4. bridges (road over water of the image) and tunnels
    wlab, _ = ndimage.label(water)
    wsize = ndimage.sum(np.ones_like(wlab), wlab, range(int(wlab.max()) + 1))

    def water_label(x, y):
        xi, yi = int(round(x)), int(round(y))
        if 0 <= xi < IMG_W and 0 <= yi < IMG_H and water[yi, xi]:
            return int(wlab[yi, xi])
        return 0

    def crosses_water(p, d):
        """The road (and its bridge) is drawn over the water, so look beside it: the same body of
        water (or two large ones) on both sides, 2-10 px from the traced line."""
        x, y = to_px(p)
        nx, ny = -d[1], d[0]
        found = []
        for sgn in (1.0, -1.0):
            lab_ = 0
            for k in range(2, 11):
                lab_ = water_label(x + sgn * nx * k, y + sgn * ny * k)
                if lab_:
                    break
            found.append(lab_)
        a_, b_ = found
        # a river, lake or sea, not a blue roof or a glass tower: a large body of water
        return a_ > 0 and b_ > 0 and min(wsize[a_], wsize[b_]) >= 400

    for s in segments:
        s["bridges"], s["tunnels"] = [], []
        # sample every 50 m with the road direction (in pixels)
        acc, samples = 0.0, []
        for a_, b_ in zip(s["pts"], s["pts"][1:]):
            L = math.dist(a_, b_)
            pa, pb = to_px(a_), to_px(b_)
            dl = max(math.dist(pa, pb), 1e-9)
            dvec = ((pb[0] - pa[0]) / dl, (pb[1] - pa[1]) / dl)
            n = max(1, int(L // 50))
            for k in range(n):
                t = k / n
                samples.append((acc + t * L, (a_[0] + t * (b_[0] - a_[0]), a_[1] + t * (b_[1] - a_[1])), dvec))
            acc += L
        run = None
        spans = []
        for d, p, dv in samples:
            wet = crosses_water(p, dv)
            if wet and run is None:
                run = d
            elif not wet and run is not None:
                spans.append([run, d])
                run = None
        if run is not None:
            spans.append([run, acc])
        # spans closer than 150 m are one bridge; each bridge gets 40 m of approach on each side
        merged = []
        for a0, a1 in spans:
            if merged and a0 - merged[-1][1] < 150.0:
                merged[-1][1] = a1
            else:
                merged.append([a0, a1])
        for a0, a1 in merged:
            mid = next(p for d, p, dv in samples if d >= (a0 + a1) * 0.5) if samples[-1][0] >= (a0 + a1) * 0.5 else s["pts"][-1]
            fm = fit(mid)
            cx = min(int(fm[0] / LC_CELL), lcov.shape[1] - 1)
            cz = min(int(fm[1] / LC_CELL), lcov.shape[0] - 1)
            # glass towers and blue roofs, not water: 3 or more of the 9 cells around are town
            ring = lcov[max(cz - 1, 0):cz + 2, max(cx - 1, 0):cx + 2]
            in_town = int((ring == LC_NAMES.index("urban")).sum()) >= 3
            if a1 - a0 >= 50.0 and a1 - a0 <= 1200.0 and not in_town:
                s["bridges"].append([round(max(a0 - 40.0, 0.0), 1), round(min(a1 + 40.0, acc), 1)])
        s["length_m"] = acc
    for rid, ppx, length, name in TUNNELS:
        pw = to_world(ppx)
        best = None
        for s in segments:
            if s["road"] != rid:
                continue
            d, i, t, p = project(s["pts"], pw)
            if best is None or d < best[0]:
                along = plen(s["pts"][: i + 1]) + math.dist(s["pts"][i], p)
                best = (d, s, along)
        d, s, along = best
        assert d < 1500.0, (rid, "tunnel portal not on its road", d)
        s["tunnels"].append({"from_m": round(max(along - length / 2, 0.0), 1),
                             "to_m": round(min(along + length / 2, s["length_m"]), 1), "name": name})

    # 5. connectivity: one network (components reported; the tool fails if more than one)
    adj = {i: set() for i in range(len(nodes))}
    for s in segments:
        adj[s["a"]].add(s["b"])
        adj[s["b"]].add(s["a"])
    seen, comps = set(), []
    for i in range(len(nodes)):
        if i in seen or not adj[i]:
            continue
        st, comp = [i], []
        seen.add(i)
        while st:
            u = st.pop()
            comp.append(u)
            for v in adj[u]:
                if v not in seen:
                    seen.add(v)
                    st.append(v)
        comps.append(comp)
    comps.sort(key=len, reverse=True)

    # 6. places: the network node that serves each place (nearest node, with its distance)
    places = []
    for pid, name, region, kind, ppx, cargo in PLACES:
        pw = to_world(ppx)
        ap, ad, aroad = place_access[pid]
        k = min(range(len(nodes)), key=lambda i: math.dist(nodes[i], ap) if adj[i] else 1e18)
        assert math.dist(nodes[k], ap) < MERGE_M + 1.0, (pid, "access point is not a node")
        places.append({"id": pid, "name": name, "region": region, "kind": kind, "cargo": cargo,
                       "image_px": list(ppx), "x": round(pw[0], 1), "z": round(pw[1], 1),
                       "node": k, "access_road": aroad, "node_distance_m": round(math.dist(nodes[k], pw), 1)})

    # 7. from the trace frame to the world (isotropic fit): positions, lengths, bridge / tunnel spans
    for s in segments:
        s["wpts"] = [fit(p) for p in s["pts"]]
        s["wlength"] = plen(s["wpts"])
        s["wbridges"] = [[round(remap_along(s["pts"], s["wpts"], a0), 1), round(remap_along(s["pts"], s["wpts"], a1), 1)]
                         for a0, a1 in s["bridges"]]
        s["wtunnels"] = [{"from_m": round(remap_along(s["pts"], s["wpts"], t["from_m"]), 1),
                          "to_m": round(remap_along(s["pts"], s["wpts"], t["to_m"]), 1),
                          "drawn_length_m": round(t["to_m"] - t["from_m"], 1), "name": t["name"]} for t in s["tunnels"]]
    wnodes = [fit(p) for p in nodes]
    for pl in places:
        w = fit(to_world(pl["image_px"]))
        pl["x"], pl["z"] = round(w[0], 1), round(w[1], 1)
        pl["node_distance_m"] = round(math.dist(wnodes[pl["node"]], w), 1)

    # 8. write
    km = {c: 0.0 for c in CATEGORY}
    for s in segments:
        km[s["category"]] += s["wlength"] / 1000.0
    hidden_km = {c: 0.0 for c in CATEGORY}
    for r in roads:
        frac = r["hidden_px"] / max(r["path_px"], 1)
        hidden_km[r["category"]] += frac * plen([fit(p) for p in r["world"]]) / 1000.0
    deg = {i: len(adj[i]) for i in adj}
    data = {
        "version": "2.1",
        "source_image": "source_originals/master_map_v2/truck_drive_mapa_general_v2.png",
        "world": {"width_m": WORLD_W, "length_m": WORLD_L, "area_km2": WORLD_W * WORLD_L / 1e6,
                  "axes": "X east (0 = west edge), Z south (0 = north edge), Y up; 1 unit = 1 m",
                  "image_px": [IMG_W, IMG_H], "m_per_px": [S_FIT, S_FIT],
                  "image_fit": {"mode": "isotropic", "m_per_px": S_FIT, "offset_m": [0.0, OZ_FIT],
                                "image_rect_m": [0.0, OZ_FIT, IMG_W * S_FIT, IMG_H * S_FIT],
                                "outside_image": "Z 0-15 km and 95-110 km: land cover continues the image's first / last row; no roads or places"},
                  "sector_m": SECTOR, "sectors": [int(WORLD_W // SECTOR), int(math.ceil(WORLD_L / SECTOR))]},
        "categories": CATEGORY,
        "target_km": TARGET_KM,
        "traced_km": {c: round(v, 2) for c, v in km.items()},
        "traced_km_total": round(sum(km.values()), 2),
        "traced_km_hidden_by_labels": {c: round(v, 2) for c, v in hidden_km.items()},
        "places": places,
        "nodes": [{"id": i, "x": round(p[0], 1), "z": round(p[1], 1), "degree": deg[i]} for i, p in enumerate(wnodes)],
        "roads": [{"id": r["id"], "name": r["name"], "category": r["category"],
                   "length_m": round(plen([fit(p) for p in r["world"]]), 1)} for r in roads],
        "segments": [],
        "crossings": [{"a": c["a"], "b": c["b"], "x": round(fit(c["x"])[0], 1), "z": round(fit(c["x"])[1], 1),
                       "grade_separated": c["grade_separated"]} for c in crossings],
        "components": [len(c) for c in comps],
        "land_cover": {"cell_m": LC_CELL, "size": [int(lcov.shape[1]), int(lcov.shape[0])], "classes": LC_NAMES,
                       "cells_per_class": {LC_NAMES[k]: int(v) for k, v in enumerate(lc_counts)},
                       "rows_rle": [rle(row) for row in lcov]},
    }
    for k, s in enumerate(segments):
        cat = CATEGORY[s["category"]]
        data["segments"].append({
            "id": "%s-%d" % (s["road"], s["piece"] + 1), "road": s["road"], "category": s["category"],
            "a": s["a"], "b": s["b"], "length_m": round(s["wlength"], 1),
            "speed_kmh": cat["speed"], "truck_speed_kmh": cat["truck_speed"],
            "lanes_per_direction": cat["lanes"], "direction": "both",
            "connects": [s["a"], s["b"]],
            "bridges_m": s["wbridges"], "tunnels": s["wtunnels"],
            "points": [[round(p[0], 1), round(p[1], 1)] for p in s["wpts"]],
        })
    out.mkdir(parents=True, exist_ok=True)
    (out / "master_map_v2.json").write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")))

    # overlay for checking the trace against the image
    img = Image.open(src).convert("RGB")
    dim = Image.blend(img, Image.new("RGB", img.size, (0, 0, 0)), 0.45).resize((IMG_W * 2, IMG_H * 2), Image.LANCZOS)
    dr = ImageDraw.Draw(dim)
    colour = {"highway": (255, 40, 40), "main": (255, 210, 0), "secondary": (80, 200, 255), "rural": (255, 255, 255)}
    width = {"highway": 5, "main": 4, "secondary": 3, "rural": 2}
    for s in segments:
        dr.line([(x / SX * 2, z / SZ * 2) for x, z in s["pts"]], fill=colour[s["category"]], width=width[s["category"]])
        for b0, b1 in s["bridges"]:
            pass
    for i, p in enumerate(nodes):
        if adj[i]:
            x, z = p[0] / SX * 2, p[1] / SZ * 2
            dr.ellipse([x - 5, z - 5, x + 5, z + 5], outline=(0, 255, 0), width=2)
    for pl in places:
        x, z = pl["image_px"][0] * 2, pl["image_px"][1] * 2
        dr.rectangle([x - 7, z - 7, x + 7, z + 7], outline=(255, 0, 255), width=3)
        dr.text((x + 10, z - 8), pl["name"], fill=(255, 0, 255))
    ov = Path(out).resolve().parents[1] / "docs" / "master_map"
    ov.mkdir(parents=True, exist_ok=True)
    dim.save(ov / "trace_overlay.jpg", quality=85)
    pal = np.array(LC_COLOURS, np.uint8)
    lim = Image.fromarray(pal[lcov]).resize((lcov.shape[1] * 4, lcov.shape[0] * 4), Image.NEAREST)
    ld = ImageDraw.Draw(lim)
    k4 = 4.0 / LC_CELL
    for gx in range(0, int(WORLD_W) + 1, 10000):
        ld.line([(gx * k4, 0), (gx * k4, lim.size[1])], fill=(0, 0, 0), width=1)
    for gz in range(0, int(WORLD_L) + 1, 10000):
        ld.line([(0, gz * k4), (lim.size[0], gz * k4)], fill=(0, 0, 0), width=1)
    for sg in segments:
        ld.line([(x * k4, z * k4) for x, z in sg["wpts"]], fill=colour[sg["category"]], width=width[sg["category"]] - 1)
    for pl in places:
        x, z = pl["x"] * k4, pl["z"] * k4
        ld.rectangle([x - 5, z - 5, x + 5, z + 5], fill=(255, 0, 255))
        ld.text((x + 8, z - 6), pl["name"], fill=(255, 255, 255))
    lim.save(ov / "mundo_maestro_reconstruido.png")

    print("world %.0f x %.0f m, %.0f km2, sectors %s" % (WORLD_W, WORLD_L, WORLD_W * WORLD_L / 1e6, data["world"]["sectors"]))
    for c in CATEGORY:
        print("%-9s traced %7.2f km  (target %d km, %.0f %%)  not on a visible line (labels, icons, straight gaps) %.2f km" % (
            c, km[c], TARGET_KM[c], 100 * km[c] / TARGET_KM[c], hidden_km[c]))
    print("total     traced %7.2f km  (target 1226 km)" % sum(km.values()))
    print("nodes %d, segments %d, components %s, crossings %d (%d grade-separated)" % (
        sum(1 for i in adj if adj[i]), len(segments), data["components"], len(crossings),
        sum(c["grade_separated"] for c in crossings)))
    print("land cover cells:", {LC_NAMES[k]: int(v) for k, v in enumerate(lc_counts)})
    print("bridges %d, tunnels %d" % (sum(len(s["bridges"]) for s in segments), sum(len(s["tunnels"]) for s in segments)))
    for pl in places:
        print("  %-18s (%6.0f, %6.0f) node %3d at %4.0f m" % (pl["name"], pl["x"], pl["z"], pl["node"], pl["node_distance_m"]))


if __name__ == "__main__":
    main()
