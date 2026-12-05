#!/usr/bin/env python3
"""Terrain model of the master world (phase 4), from the master map image and the traced data.

    python3 tools/master_map/build_master_terrain.py \
        source_originals/master_map_v2/truck_drive_mapa_general_v2.png data/master_map

Reads data/master_map/master_map_v2.json (fit, land cover, roads, tunnels) and writes
data/master_map/master_terrain_v2.json: coarse grids that Godot samples (bilinear) and refines per
8 m vertex with noise, roads and water (scripts/world/master_sector/master_terrain_model.gd).

Grids (world frame: X east, Z south, metres; the image fitted without stretching, 78.125 m/px):
  water_sdf   78.125 m  int8 x 5 m   signed distance to the nearest water edge (+ land, - water),
                                     water = sea + rivers + lakes of the image, clamped to +-635 m
  sea_sdf    312.5 m    int16 m      signed distance to the sea shore (+ land), clamped
  water_level 312.5 m   int16 dm     water surface of the nearest water (sea 0 m; rivers rise
                                     inland at 1.2 m/km along the water; the reservoir is level)
  land_h     312.5 m    int16 dm     smooth land height before the 8 m detail (relief by land
                                     cover class rising away from the water, valleys at the rivers)
  cliff      312.5 m    uint8 0-255  coastal cliff factor (steep coast where hills meet the sea)
Plus: the reservoir (Represa del Norte: level, outline centre) and its dam (position, direction,
length, height), and the ridges added over the two tunnels drawn on the map.

The image has no heights: every height here is a modelling choice (documented in
docs/MASTER_MAP.md), the water, the coast and the classes are the image's.
"""
import base64
import gzip
import heapq
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, str(Path(__file__).resolve().parent))
import trace_master_map as tm  # noqa: E402

P = tm.S_FIT                     # 78.125 m per pixel (and per fine grid cell)
WX, WZ = tm.IMG_W, int(round(tm.WORLD_L / P))   # 1536 x 1408
TOP = int(round(tm.OZ_FIT / P))  # 192: first image row in the world grid
COARSE = 4                       # coarse grids: 4 px = 312.5 m
RIVER_SLOPE = 0.0012             # water level rise along the rivers (m per m)
SEA_MOUTH = 0.3                  # river level where it meets the sea (m)
DAM_HEAD = 38.0                  # the reservoir lies this far above the river below the dam (m)
DAM_CREST = 6.0                  # crest above the reservoir level (m)
DAM_PX = (1333, 345)             # the dam drawn below the reservoir (image px); the river leaves southwards
# relief above the nearest water by land cover class (m), and how fast it rises (m)
LC = ["sea", "lake_river", "snow", "urban", "quarry", "beach", "mountain", "forest", "grassland", "fields", "no_data"]
RELIEF = {"sea": 2.0, "lake_river": 3.0, "snow": 1900.0, "urban": 10.0, "quarry": 70.0, "beach": 3.0,
          "mountain": 900.0, "forest": 95.0, "grassland": 40.0, "fields": 16.0, "no_data": 60.0}
RISE = {"snow": 5000.0, "mountain": 3200.0, "forest": 1500.0}   # default 1100 m


def pack(arr, dtype):
    raw = np.ascontiguousarray(arr.astype(dtype)).tobytes()
    return base64.b64encode(gzip.compress(raw, 9)).decode("ascii"), len(raw)


def grid_entry(arr, dtype, cell, scale, desc):
    b64, n = pack(arr, dtype)
    return {"w": int(arr.shape[1]), "h": int(arr.shape[0]), "cell_m": cell, "type": np.dtype(dtype).name,
            "scale": scale, "bytes": n, "gzip_b64": b64, "about": desc}


def main():
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    data = json.loads((out / "master_map_v2.json").read_text())
    a = np.asarray(Image.open(src).convert("RGB")).astype(int)

    # ---------------------------------------------------------------- water in the world grid
    wm_img = tm.water_mask(a)
    wl, _ = ndimage.label(wm_img)
    edge = np.unique(np.concatenate([wl[:, -1], wl[-1, :]]))
    sea_img = np.isin(wl, edge[edge > 0])
    # not map (legend, title, photo): no water drawn there; take the land cover's (no water)
    lc_rows = data["land_cover"]["rows_rle"]
    lc = np.zeros((len(lc_rows), data["land_cover"]["size"][0]), np.uint8)
    for j, row in enumerate(lc_rows):
        k, num = 0, ""
        for ch in row:
            if ch.isdigit():
                num += ch
            else:
                n = int(num)
                lc[j, k:k + n] = ord(ch) - 97
                k += n
                num = ""
    sea = np.zeros((WZ, WX), bool)
    water = np.zeros((WZ, WX), bool)
    # no water where the image is not map (legend icons, title, photo inset)
    iy, ix = np.mgrid[0:tm.IMG_H, 0:tm.IMG_W]
    inmap = np.vectorize(tm.in_map)(ix + 0.5, iy + 0.5)
    sea[TOP:TOP + tm.IMG_H] = sea_img & inmap
    water[TOP:TOP + tm.IMG_H] = wm_img & inmap
    # south of the image: sea where the land cover continues the sea (columns of 500 m cells)
    cell_x = np.minimum((np.arange(WX) * P / 500.0).astype(int), lc.shape[1] - 1)
    for z in range(TOP + tm.IMG_H, WZ):
        cz = min(int((z + 0.5) * P / 500.0), lc.shape[0] - 1)
        row = lc[cz, cell_x] == 0
        sea[z] = row
        water[z] = row
    # the dam is drawn as a big striped wall below the reservoir: that drawing is not water
    water[TOP + 331:TOP + 372, 1280:1386] = False
    # blue roofs, glass towers and icons are not water: inland water spots under 150 px (0.9 km2)
    # and inland water inside towns (urban land cover) are dropped
    urban_px = np.zeros((WZ, WX), bool)
    cz_ = np.minimum(((np.arange(WZ) + 0.5) * P / 500.0).astype(int), lc.shape[0] - 1)
    urban_px = (lc[cz_][:, cell_x] == 3)
    lab_i, ni = ndimage.label(water & ~sea, structure=np.ones((3, 3), bool))
    size_i = ndimage.sum(np.ones_like(lab_i), lab_i, range(ni + 1))
    small = np.isin(lab_i, [k for k in range(1, ni + 1) if size_i[k] < 150])
    water &= ~(small | (urban_px & ~sea & ~ndimage.binary_dilation(~urban_px, iterations=3)))
    # the water of the image is drawn wide (3-8 px lines): rivers are built narrower (the edge moves
    # 45 m into the water), lakes and the sea keep their outline
    d_in = ndimage.distance_transform_edt(water) * P
    d_out = ndimage.distance_transform_edt(~water) * P
    sdf = np.where(water, -(d_in - 0.5 * P), d_out - 0.5 * P)
    inland = water & ~sea
    wide = ndimage.binary_opening(inland, structure=np.ones((7, 7), bool))
    lab_w, nw = ndimage.label(wide)
    sizes = ndimage.sum(np.ones_like(lab_w), lab_w, range(nw + 1))
    lake = np.isin(lab_w, [k for k in range(1, nw + 1) if sizes[k] >= 60])
    lake = ndimage.binary_dilation(lake, iterations=2) & inland
    river = inland & ~lake
    near_river = ndimage.distance_transform_edt(~river) * P < 200.0
    sdf = np.where(near_river & ~lake & ~sea, sdf + 45.0, sdf)
    water_sdf = np.clip(np.round(sdf / 5.0), -127, 127).astype(np.int8)

    # ---------------------------------------------------------------- the reservoir and its dam
    rep = data["places"][[p["id"] for p in data["places"]].index("represa_norte")]
    rpx = (int(round(rep["x"] / P)), int(round(rep["z"] / P)))
    lab_l, nl = ndimage.label(lake)
    best, bd = 0, 1e18
    for k in range(1, nl + 1):
        ys, xs = np.nonzero(lab_l == k)
        if ys.size < 200:
            continue
        d = np.min((xs - rpx[0]) ** 2 + (ys - rpx[1]) ** 2)
        if d < bd:
            best, bd = k, d
    # the name label and the icon are drawn on the lake: they are water
    res0 = lab_l == best
    for (x0, y0), (x1, y1) in [((1282, 305), (1420, 331)), ((1330, 272), (1374, 302))]:
        res0[TOP + y0:TOP + y1, x0:x1] = True
    reservoir = ndimage.binary_fill_holes(ndimage.binary_closing(res0, iterations=3))
    water |= reservoir
    lake |= reservoir
    d_in = ndimage.distance_transform_edt(water) * P
    d_out = ndimage.distance_transform_edt(~water) * P
    sdf = np.where(water, -(d_in - 0.5 * P), d_out - 0.5 * P)
    sdf = np.where(near_river & ~lake & ~sea, sdf + 45.0, sdf)
    water_sdf = np.clip(np.round(sdf / 5.0), -127, 127).astype(np.int8)
    assert best and math.sqrt(bd) * P < 4000.0, ("no reservoir near Represa del Norte", math.sqrt(bd) * P)

    # ---------------------------------------------------------------- water levels (Dijkstra along the water)
    INF = 1e18
    level = np.full((WZ, WX), INF)
    nb = [(-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0), (-1, -1, 1.4142), (-1, 1, 1.4142), (1, -1, 1.4142), (1, 1, 1.4142)]

    def flood(seeds, passable):
        h = []
        for (z, x), v in seeds:
            if v < level[z, x]:
                level[z, x] = v
                heapq.heappush(h, (v, z, x))
        while h:
            v, z, x = heapq.heappop(h)
            if v > level[z, x]:
                continue
            for dz, dx, w in nb:
                zz, xx = z + dz, x + dx
                if 0 <= zz < WZ and 0 <= xx < WX and passable[zz, xx]:
                    nv = v + w * P * RIVER_SLOPE
                    if nv < level[zz, xx]:
                        level[zz, xx] = nv
                        heapq.heappush(h, (nv, zz, xx))

    sea_z, sea_x = np.nonzero(sea)
    level[sea] = 0.0
    shore = sea & ndimage.binary_dilation(water & ~sea)
    flood([((z, x), SEA_MOUTH) for z, x in zip(*np.nonzero(shore))], water & ~sea & ~reservoir)
    # the dam: where the river below reaches the reservoir first (lowest level next to it)
    # the dam is drawn on the map: the outlet is the reservoir's shore point nearest to it; the river
    # below takes the level of the nearest water that reaches the sea (the drawn foam below the dam
    # is not detected as water)
    dpx = (TOP + DAM_PX[1], DAM_PX[0])
    edge_r = ndimage.binary_dilation(reservoir) & ~reservoir
    ez, ex = np.nonzero(edge_r)
    k = int(np.argmin((ez - dpx[0]) ** 2 + (ex - dpx[1]) ** 2))
    outlet = (int(ez[k]), int(ex[k]))
    reached0 = level < INF
    dist_r, ind_r = ndimage.distance_transform_edt(~reached0, return_indices=True)
    outlet_gap_m = float(dist_r[dpx]) * P
    below = float(level[ind_r[0][dpx], ind_r[1][dpx]]) + outlet_gap_m * RIVER_SLOPE
    print("reservoir outlet at px", outlet, "gap to the drawn river below %.0f m" % outlet_gap_m)
    lake_level = below + DAM_HEAD
    level[reservoir] = lake_level
    # rivers that feed the reservoir: their levels rise from the reservoir's
    flood([((z, x), lake_level) for z, x in zip(*np.nonzero(reservoir))], water & ~sea & ~reservoir & (level >= INF))
    # direction across the outlet: from the outlet towards the reservoir's nearest pixels
    rzs, rxs = np.nonzero(reservoir)
    near = np.argsort((rzs - outlet[0]) ** 2 + (rxs - outlet[1]) ** 2)[:40]
    flow = np.array([np.mean(rxs[near]) - dpx[1], np.mean(rzs[near]) - dpx[0]])
    flow /= max(np.linalg.norm(flow), 1e-9)
    across = np.array([-flow[1], flow[0]])
    # dam length: the water width across the outlet (+ 60 m into each bank)
    def wet_run(sign):
        n = 0
        while n < 40:
            px = outlet[1] + across[0] * sign * (n + 1)
            pz = outlet[0] + across[1] * sign * (n + 1)
            if not (0 <= int(round(pz)) < WZ and 0 <= int(round(px)) < WX) or not water[int(round(pz)), int(round(px))]:
                break
            n += 1
        return n
    wl_ = wet_run(1)
    wr_ = wet_run(-1)
    centre_px = (outlet[1] + across[0] * (wl_ - wr_) * 0.5, outlet[0] + across[1] * (wl_ - wr_) * 0.5)
    dam_len = min(max((wl_ + wr_ + 1) * P + 120.0, 420.0), 900.0)
    # unreached water (cut off from the sea in the image): level from the nearest reached water
    reached = level < INF
    idx = ndimage.distance_transform_edt(~reached, return_distances=False, return_indices=True)
    level = level[idx[0], idx[1]]

    # ---------------------------------------------------------------- land height
    cls = lc.copy()
    nd = cls == LC.index("no_data")
    cidx = ndimage.distance_transform_edt(nd, return_distances=False, return_indices=True)
    cls = cls[cidx[0], cidx[1]]
    relief_c = np.vectorize(lambda c: RELIEF[LC[c]])(cls).astype(float)
    # "mountain" is also the class of hilly ground the colour rules do not name: only the northern
    # range (Z < 30 km, the snow peaks' side) is high mountain; further south it is 300 m hills
    zc = (np.arange(cls.shape[0])[:, None] + 0.5) * 500.0
    north = 1.0 - np.clip((zc - 30000.0) / 15000.0, 0.0, 1.0)
    relief_c = np.where(cls == LC.index("mountain"), 300.0 + (RELIEF["mountain"] - 300.0) * north, relief_c)
    rise_c = np.vectorize(lambda c: RISE.get(LC[c], 1100.0))(cls).astype(float)
    # to the fine grid (125 m cells -> 78 m px), smoothed so class borders are gentle
    zz = np.minimum(((np.arange(WZ) + 0.5) * P / 500.0).astype(int), cls.shape[0] - 1)
    xx = np.minimum(((np.arange(WX) + 0.5) * P / 500.0).astype(int), cls.shape[1] - 1)
    relief = ndimage.gaussian_filter(relief_c[zz][:, xx], 9.0)
    rise = ndimage.gaussian_filter(rise_c[zz][:, xx], 9.0)
    dist_w = ndimage.distance_transform_edt(~water) * P
    floor = level.copy()
    land = floor + 1.5 + relief * (1.0 - np.exp(-dist_w / rise))
    # around the reservoir the banks stand above the water; the valley below the dam is narrow
    land = np.where(water, level - 3.0, land)
    land = ndimage.gaussian_filter(land, 1.5)
    land = np.maximum(land, np.where(water, -1e9, floor + 1.2))
    # roads of the graph run in valleys: within ~1 km of a road the land is eased towards its
    # broad (3 km) shape, so the roads' grades stay drivable without bridges over every dip
    road_px = np.zeros((WZ, WX), bool)
    for sg in data["segments"]:
        pts = np.array(sg["points"], float)
        for p0, p1 in zip(pts, pts[1:]):
            n = max(int(np.linalg.norm(p1 - p0) / 20.0), 1)
            for t in np.linspace(0.0, 1.0, n + 1):
                q = p0 + (p1 - p0) * t
                road_px[min(int(q[1] / P), WZ - 1), min(int(q[0] / P), WX - 1)] = True
    road_d = ndimage.distance_transform_edt(~road_px) * P
    broad = ndimage.gaussian_filter(land, 12.0)
    valley = np.exp(-(road_d / 900.0) ** 2) * 0.75
    eased = np.maximum(land + (broad - land) * valley, floor + 1.2)
    land = np.where(water, land, eased)
    # tunnels drawn on the map go through a hill: a ridge over each, at least 45 m over its portals
    ridges = []
    for sg in data["segments"]:
        for t in sg["tunnels"]:
            pts = np.array(sg["points"], float)
            seg_len = np.r_[0.0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
            def at(s):
                return np.array([np.interp(s, seg_len, pts[:, 0]), np.interp(s, seg_len, pts[:, 1])])
            pa, pb = at(t["from_m"]), at(t["to_m"])
            ha = land[int(pa[1] / P), int(pa[0] / P)]
            hb = land[int(pb[1] / P), int(pb[0] / P)]
            top = max(ha, hb) + 45.0
            ss = np.linspace(t["from_m"] - 150, t["to_m"] + 150, 40)
            line = np.array([at(s) for s in ss])
            gz, gx = np.mgrid[0:WZ, 0:WX]
            box = (slice(max(int(line[:, 1].min() / P) - 15, 0), min(int(line[:, 1].max() / P) + 15, WZ)),
                   slice(max(int(line[:, 0].min() / P) - 15, 0), min(int(line[:, 0].max() / P) + 15, WX)))
            bx, bz = (gx[box] + 0.5) * P, (gz[box] + 0.5) * P
            d = np.full(bx.shape, 1e9)
            for p0, p1 in zip(line, line[1:]):
                ab = p1 - p0
                tt = np.clip(((bx - p0[0]) * ab[0] + (bz - p0[1]) * ab[1]) / max(ab @ ab, 1e-9), 0, 1)
                d = np.minimum(d, np.hypot(bx - (p0[0] + ab[0] * tt), bz - (p0[1] + ab[1] * tt)))
            w = np.exp(-(d / 450.0) ** 2)
            sub = land[box]
            land[box] = np.where(water[box], sub, sub + np.maximum(top - sub, 0.0) * w)
            ridges.append({"road": sg["id"], "name": t["name"], "top_m": round(float(top), 1),
                           "portals": [[round(float(pa[0]), 1), round(float(pa[1]), 1)], [round(float(pb[0]), 1), round(float(pb[1]), 1)]]})

    # ---------------------------------------------------------------- coast: cliffs and beaches
    d_sea = ndimage.distance_transform_edt(~sea) * P
    sea_sdf = np.where(sea, -ndimage.distance_transform_edt(sea) * P, d_sea)
    beachy = np.isin(cls, [LC.index("beach"), LC.index("urban"), LC.index("fields")])[zz][:, xx]
    hilly = np.isin(cls, [LC.index("forest"), LC.index("mountain"), LC.index("grassland"), LC.index("quarry")])[zz][:, xx]
    cliff = (hilly & ~beachy & (d_sea < 900.0)).astype(float)
    cliff = ndimage.gaussian_filter(cliff, 3.0) * (d_sea < 1500.0)

    def coarse(arr, fn=np.mean):
        h, w = arr.shape[0] // COARSE, arr.shape[1] // COARSE
        return fn(fn(arr[:h * COARSE, :w * COARSE].reshape(h, COARSE, w, COARSE), axis=3), axis=1)

    out_d = {
        "version": "2.1",
        "about": "Terrain model of the master world (phase 4). Heights are modelled (the image has none); "
                 "water, coast and land cover classes are the image's. See docs/MASTER_MAP.md.",
        "world": data["world"],
        "params": {"river_slope_m_per_km": RIVER_SLOPE * 1000, "sea_mouth_m": SEA_MOUTH, "dam_head_m": DAM_HEAD,
                   "river_edge_inset_m": 45.0, "relief_m": RELIEF, "rise_m": RISE},
        "grids": {
            "water_sdf": grid_entry(water_sdf, np.int8, P, 5.0, "signed distance to water (m/5), + land"),
            "sea_sdf": grid_entry(np.clip(coarse(sea_sdf), -32000, 32000), np.int16, P * COARSE, 1.0, "signed distance to the sea shore (m)"),
            "water_level": grid_entry(np.round(coarse(level) * 10), np.int16, P * COARSE, 0.1, "water surface of the nearest water (dm)"),
            "land_h": grid_entry(np.round(coarse(land) * 10), np.int16, P * COARSE, 0.1, "smooth land height (dm)"),
            "road_dist": grid_entry(np.clip(np.round(coarse(road_d, np.min) / 20.0), 0, 255), np.uint8, P * COARSE, 20.0, "distance to the nearest graph road (m/20)"),
            "cliff": grid_entry(np.round(np.clip(coarse(cliff), 0, 1) * 255), np.uint8, P * COARSE, 1.0 / 255.0, "coastal cliff factor"),
        },
        "reservoir": {"name": "Represa del Norte", "level_m": round(lake_level, 2), "area_km2": round(float(reservoir.sum()) * P * P / 1e6, 2),
                      "centre": [round(float(np.mean(rxs) + 0.5) * P, 1), round(float(np.mean(rzs) + 0.5) * P, 1)]},
        "dam": {"x": round((centre_px[0] + 0.5) * P, 1), "z": round((centre_px[1] + 0.5) * P, 1),
                "dir": [round(float(flow[0]), 4), round(float(flow[1]), 4)],
                "length_m": round(dam_len, 1), "crest_m": round(lake_level + DAM_CREST, 2), "foot_m": round(below - 2.0, 2),
                "about": "gravity dam across the reservoir's outlet; dir points from the river below into the reservoir"},
        "tunnel_ridges": ridges,
    }
    (out / "master_terrain_v2.json").write_text(json.dumps(out_d, ensure_ascii=False, separators=(",", ":")))
    print("terrain model: land %.0f..%.0f m, water %.1f..%.1f m; reservoir %.1f m (%.1f km2), dam %.0f m long at (%.0f, %.0f)" % (
        land[~water].min(), land[~water].max(), level[water].min(), level[water].max(), lake_level,
        out_d["reservoir"]["area_km2"], dam_len, out_d["dam"]["x"], out_d["dam"]["z"]))
    print("file %.2f MB" % ((out / "master_terrain_v2.json").stat().st_size / 1e6))
    for r in ridges:
        print("tunnel ridge", r)
    # preview: hillshade of the model with water
    hs = np.where(water, np.nan, land)
    gy, gx = np.gradient(np.nan_to_num(hs, nan=0.0), P)
    shade = np.clip(0.6 + (-gx * 0.7 - gy * 0.7) * 2.0, 0.15, 1.0)
    hn = np.clip(np.nan_to_num(hs, nan=0.0) / 1400.0, 0, 1)
    rgb = np.stack([0.35 + 0.6 * hn, 0.55 + 0.35 * hn, 0.30 + 0.6 * hn], -1) * shade[..., None]
    rgb[sea] = [0.10, 0.25, 0.45]
    rgb[water & ~sea] = [0.25, 0.55, 0.80]
    rgb[reservoir] = [0.15, 0.45, 0.75]
    im = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).resize((WX // 2, WZ // 2), Image.LANCZOS)
    ov = out.resolve().parents[1] / "docs" / "master_map"
    im.save(ov / "modelo_terreno.jpg", quality=88)


if __name__ == "__main__":
    main()
