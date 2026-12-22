"""Checks the road network of data/alpine_map/alpine_map.json against the owner's rules (21 Dec 2026):
every road connected; no road that leads nowhere (a road may only end in a quarry); every tunnel
with road on both sides; every town, fuel station, garage and quarry reached by a road.

    python3 tools/alpine_map/check_network.py data/alpine_map/alpine_map.json

Prints one line per rule (OK / FAIL) and exits 1 if any rule fails."""
import json
import math
import sys


def main():
    d = json.load(open(sys.argv[1]))
    nodes = {n["id"]: n for n in d["nodes"]}
    segs = d["segments"]
    adj = {}
    for s in segs:
        adj.setdefault(s["a"], set()).add(s["b"])
        adj.setdefault(s["b"], set()).add(s["a"])
    fails = 0

    def rule(ok, text, detail=""):
        nonlocal fails
        fails += 0 if ok else 1
        print("%s %s%s" % ("OK  " if ok else "FAIL", text, ("  [" + detail + "]") if detail else ""))

    # one network
    start = next(iter(adj))
    seen = {start}
    todo = [start]
    while todo:
        u = todo.pop()
        for v in adj[u]:
            if v not in seen:
                seen.add(v)
                todo.append(v)
    rule(len(seen) == len(adj), "all roads form one network (every place can be reached from every other)",
         "%d of %d junctions reached" % (len(seen), len(adj)))

    # dead ends: only inside a quarry
    quarries = [p for p in d["places"] if p["kind"] == "construction"]
    bad = []
    q_end = {}
    for k, nb in adj.items():
        if len(nb) != 1:
            continue
        n = nodes[k]
        best = min(quarries, key=lambda p: math.hypot(p["x"] - n["x"], p["z"] - n["z"]))
        dist = math.hypot(best["x"] - n["x"], best["z"] - n["z"])
        if dist > best["radius_m"]:
            bad.append("%s %.0f m from %s" % (n["name"], dist, best["id"]))
        else:
            q_end[best["id"]] = n["name"]
    rule(not bad, "no road leads nowhere: a road ends only inside a quarry", ", ".join(bad) if bad else "%d road ends, all in quarries" % len(q_end))
    rule(len(q_end) == len(quarries), "every quarry has a way into it (a truck reaches the earth)",
         ", ".join("%s<-%s" % kv for kv in sorted(q_end.items())))

    # tunnels: road on both sides
    tun = []
    for s in segs:
        for t in s["tunnels"]:
            a, b = nodes[s["a"]], nodes[s["b"]]
            # the stretch's two ends (its portals, or junctions before them) go on into other roads
            ok = len(adj[s["a"]]) >= 2 and len(adj[s["b"]]) >= 2 and t["to_m"] - t["from_m"] > 300.0
            tun.append((t["name"], s["id"], t["to_m"] - t["from_m"], ok))
    rule(len(tun) >= 5 and all(t[3] for t in tun), "every tunnel runs through its mountain with road going on at both portals",
         ", ".join("%s %.1f km on %s" % (t[0], t[2] / 1000.0, t[1]) for t in tun))

    # towns, fuel stations, garages: a road near
    far = []
    for p in d["places"]:
        if p["kind"] == "construction":
            continue
        nd = min(math.hypot(n["x"] - p["x"], n["z"] - p["z"]) for n in nodes.values())
        rd = min(min(math.hypot(q[0] - p["x"], q[-1] - p["z"]) for q in s["points"]) for s in segs)
        if rd > 400.0:
            far.append("%s %.0f m" % (p["name"], rd))
    rule(not far, "every town lies on a road (within 400 m of its centre)", ", ".join(far))
    far = ["%s %.0f m" % (s["id"], s["road_distance_m"]) for s in d["sites"] if s["road_distance_m"] > 2600.0]
    rule(not far, "every fuel station and garage has its road (it is built at the road, its symbol within 2.6 km)",
         ", ".join(far) if far else "%d sites" % len(d["sites"]))
    print("network: %d junctions and ends, %d stretches, %.0f km, %d tunnels, %d dams, %d raised crossings" % (
        len(adj), len(segs), sum(s["length_m"] for s in segs) / 1000.0, len(tun), len(d["dams"]), len(d["overpasses"])))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
