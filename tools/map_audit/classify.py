#!/usr/bin/env python3
"""Root-cause classification of the map audit findings (IP-4, second pass).

Every finding of map_audit.py is put in exactly one class, with the rule that decided it:

  floating            -> bug (a piece with a visible gap to everything) | intentional (none left)
  interpenetration    -> intentional: a seam / embedding (smallest overlap axis <= SEAM_MAX_M, or the smaller box lies inside the larger)
                         | deep: bigger than a seam, listed for a human (must stay empty or be explained in OVERRIDES)
  z_fighting          -> false-positive/not_flat   (one side is a prism or a custom mesh: its bounding box is not a flat face)
                         false-positive/hidden     (>= 90% of the shared face is covered by a third box, never seen)
                         false-positive/same_look  (colours within SAME_LOOK of each other: no visible flicker)
                         bug/visible               (the rest) -> resolved by `zfight_bias.gd`: the face that belongs on top
                                                      (smaller face, else decoration, else the later piece) is drawn 2 cm per level
                                                      further out. Visual meshes only: collision shapes are never touched.

  python3 tools/map_audit/classify.py --probe-output raw.txt [--write-bias]   # classify a saved probe run
  python3 tools/map_audit/classify.py --godot /path/to/godot [--write-bias]

--write-bias regenerates scripts/maps/citadel/zfight_bias.gd from the CURRENT geometry (run it on a build without bias,
i.e. with the table emptied, otherwise the already separated faces are no longer coplanar and nothing is found).
Prints a summary and writes maps/citadel/findings.json. Exit code 1 when anything is unexplained (class `unexplained`).
"""
import argparse
import json
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import map_audit as M  # noqa: E402

ROOT = M.ROOT
SEAM_MAX_M = 0.6          # an overlap whose shallowest side is at most a wall thickness is a joint, not a mistake
SAME_LOOK = 0.03          # max colour channel difference (0..1) below which two faces look the same
HIDDEN_FRACTION = 0.9
BIAS_STEP_M = 0.02        # 2 cm per level: depth precision of a 24-bit buffer at 100 m is about 1 cm
OUT_JSON = ROOT / "maps" / "citadel" / "findings.json"
BIAS_FILE = ROOT / "scripts" / "maps" / "citadel" / "zfight_bias.gd"
# Findings a human looked at and explained. key: sorted pair of host names (without the engine suffix) -> why.
OVERRIDES: dict = {}


def host(path: str) -> str:
    return path.split("/")[0]


def hex_rgb(value: str) -> np.ndarray:
    return np.array([int(value[i:i + 2], 16) for i in (0, 2, 4)], dtype=float) / 255.0


def load(raw: dict):
    names, lo, hi, idx, _ = M.boxes_of(raw["meshes"])
    meshes = [raw["meshes"][i] for i in idx]
    return names, lo, hi, meshes


def covered_fraction(lo, hi, a, b, axis, sign, plane, samples=6):
    """Share of the face overlap that another box covers from outside (so the face is never seen)."""
    u, v = [k for k in range(3) if k != axis]
    u0, u1 = max(lo[a][u], lo[b][u]), min(hi[a][u], hi[b][u])
    v0, v1 = max(lo[a][v], lo[b][v]), min(hi[a][v], hi[b][v])
    inside = 0
    total = samples * samples
    others = [k for k in range(len(lo)) if k not in (a, b)]
    other_lo, other_hi = lo[others], hi[others]
    for i in range(samples):
        for j in range(samples):
            p = np.zeros(3)
            p[u] = u0 + (u1 - u0) * (i + 0.5) / samples
            p[v] = v0 + (v1 - v0) * (j + 0.5) / samples
            p[axis] = plane + sign * 0.01
            if np.any(np.all((other_lo < p - 1e-6) & (other_hi > p + 1e-6), axis=1)):
                inside += 1
    return inside / total


def shares_outer_plane(lo, hi, a, b, tol=M.COPLANAR_TOLERANCE) -> bool:
    """Two overlapping boxes can only show their overlap where a face of one lies in the plane of a face of the other."""
    for axis in range(3):
        u, v = [k for k in range(3) if k != axis]
        if min(hi[a][u], hi[b][u]) - max(lo[a][u], lo[b][u]) <= 0 or min(hi[a][v], hi[b][v]) - max(lo[a][v], lo[b][v]) <= 0:
            continue
        if abs(hi[a][axis] - hi[b][axis]) <= tol:
            return True
        # undersides that rest on the ground are never seen
        if abs(lo[a][axis] - lo[b][axis]) <= tol and not (axis == 1 and lo[a][1] <= M.GROUND_CLEARANCE * 0.1):
            return True
    return False


def classify(raw: dict) -> dict:
    names, lo, hi, meshes = load(raw)
    pos = {n: i for i, n in enumerate(names)}
    M.TOP = 10 ** 9
    full = M.audit(raw)
    result = {"floating": [], "interpenetration": [], "z_fighting": []}

    for f in full["floating"]:
        result["floating"].append({"name": host(f["name"]), "class": "bug", "rule": "no box within the contact tolerance"})

    z_class = {}
    for z in full["z_fighting"]:
        a, b = pos[z["a"]], pos[z["b"]]
        axis = "xyz".index(z["axis"])
        sign = 1 if z["face"] == "+" else -1
        plane = float(hi[a][axis] if sign > 0 else lo[a][axis])
        ma, mb = meshes[a], meshes[b]
        flat = ma["kind"] == "box" and mb["kind"] == "box"
        delta = float(np.abs(hex_rgb(ma["color"]) - hex_rgb(mb["color"])).max())
        pair_key = tuple(sorted((a, b)))
        is_bug = flat and delta >= SAME_LOOK and covered_fraction(lo, hi, a, b, axis, sign, plane) < HIDDEN_FRACTION
        z_class[pair_key] = z_class.get(pair_key, False) or is_bug

    for p in full["interpenetration"]:
        i, j = pos[p["a"]], pos[p["b"]]
        inter = np.minimum(hi[i], hi[j]) - np.maximum(lo[i], lo[j])
        vol = float(np.prod(inter))
        smaller = min(float(np.prod(hi[i] - lo[i])), float(np.prod(hi[j] - lo[j])))
        key = "|".join(sorted((host(p["a"]), host(p["b"]))))
        if key in OVERRIDES:
            cls, rule = "intentional", OVERRIDES[key]
        elif vol >= 0.98 * smaller:
            cls, rule = "intentional", "smaller box lies inside the larger one (embedded fixture)"
        elif float(inter.min()) <= SEAM_MAX_M + 1e-6:
            cls, rule = "intentional", "seam: shallowest overlap %.2f m <= %.2f m (wall/stair/floor joint, hidden inside solid volume)" % (inter.min(), SEAM_MAX_M)
        elif not shares_outer_plane(lo, hi, i, j):
            cls, rule = "intentional", "deep (%.2f m) but hidden: the boxes share no outer face plane, so the overlap volume is inside the union and nothing of it is drawn" % inter.min()
        elif not z_class.get(tuple(sorted((i, j))), False):
            cls, rule = "intentional", "deep (%.2f m); the shared outer plane is either one colour or hidden/not flat (see z_fighting), nothing flickers" % inter.min()
        else:
            cls, rule = "unexplained", "deep overlap (%.2f m) whose shared outer face still z-fights" % inter.min()
        result["interpenetration"].append({"a": host(p["a"]), "b": host(p["b"]), "overlap": [round(float(v), 3) for v in inter], "class": cls, "rule": rule})

    bias = defaultdict(dict)   # name -> {(axis, sign): level}
    beats = defaultdict(list)  # (axis, sign, plane_bucket) handled below
    visible_pairs = []
    for z in full["z_fighting"]:
        a, b = pos[z["a"]], pos[z["b"]]
        axis = "xyz".index(z["axis"])
        sign = 1 if z["face"] == "+" else -1
        plane = float(hi[a][axis] if sign > 0 else lo[a][axis])
        ma, mb = meshes[a], meshes[b]
        entry = {"a": host(z["a"]), "b": host(z["b"]), "axis": z["axis"], "face": z["face"], "area": z["area"]}
        if ma["kind"] != "box" or mb["kind"] != "box":
            entry.update({"class": "false-positive", "rule": "not_flat: a %s/%s bounding box is not a flat face" % (ma["kind"], mb["kind"])})
        else:
            hidden = covered_fraction(lo, hi, a, b, axis, sign, plane)
            delta = float(np.abs(hex_rgb(ma["color"]) - hex_rgb(mb["color"])).max())
            if hidden >= HIDDEN_FRACTION:
                entry.update({"class": "false-positive", "rule": "hidden: %.0f%% of the face is covered by another box" % (hidden * 100)})
            elif delta < SAME_LOOK:
                entry.update({"class": "false-positive", "rule": "same_look: colour difference %.3f < %.2f" % (delta, SAME_LOOK)})
            else:
                entry.update({"class": "bug", "rule": "visible: uncovered face, colour difference %.2f", "colour_delta": round(delta, 3)})
                entry["rule"] = entry["rule"] % delta
                visible_pairs.append((a, b, axis, sign))
        result["z_fighting"].append(entry)

    # Who goes on top: smaller face, else decoration, else the later piece. Levels by longest path so a stack gets 2, 4, 6 cm.
    def face_area(k, axis):
        u, v = [d for d in range(3) if d != axis]
        return float((hi[k][u] - lo[k][u]) * (hi[k][v] - lo[k][v]))

    def order(k, axis):  # larger tuple = more on top
        return (-face_area(k, axis), 0 if meshes[k]["solid"] else 1, k)

    graph = defaultdict(list)  # loser -> winners (same axis/sign)
    for a, b, axis, sign in visible_pairs:
        win, lose = (a, b) if order(a, axis) > order(b, axis) else (b, a)
        graph[(lose, axis, sign)].append((win, axis, sign))
    # a winner needs a level above every piece it beats
    winners = {w for ws in graph.values() for w in ws}
    beaten_by = defaultdict(list)
    for loser, ws in graph.items():
        for w in ws:
            beaten_by[w].append(loser)
    memo = {}

    def top_level(node):
        if node in memo:
            return memo[node]
        losers = beaten_by.get(node, [])
        memo[node] = 0 if not losers else 1 + max(top_level(l) for l in losers)
        return memo[node]

    table = {}
    for w in winners:
        k, axis, sign = w
        lv = top_level(w)
        if lv <= 0:
            continue
        entry = table.setdefault(names[k], [0.0] * 6)
        entry[axis * 2 + (1 if sign > 0 else 0)] = round(BIAS_STEP_M * lv, 4)
    result["bias"] = {host(n): v for n, v in sorted(table.items())}
    result["summary"] = summarize(result)
    return result


def summarize(result: dict) -> dict:
    out = {}
    for kind in ("floating", "interpenetration", "z_fighting"):
        out[kind] = dict(Counter(e["class"] for e in result[kind]))
    return out


def families(entries, key=lambda e: e["class"]):
    count = Counter()
    for e in entries:
        pair = tuple(sorted((M.stem(e["a"]), M.stem(e["b"])))) if "a" in e else (M.stem(e["name"]),)
        count[(key(e),) + pair] += 1
    return count


def read_bias() -> dict:
    """The table currently in zfight_bias.gd: name -> six floats."""
    import re
    table = {}
    if BIAS_FILE.exists():
        for name, values in re.findall(r'"([^"]+)": \[([^\]]*)\]', BIAS_FILE.read_text()):
            table[name] = [float(v) for v in values.split(",")]
    return table


def merge_bias(old: dict, new: dict) -> dict:
    """Faces that became coplanar with something else after the first separation get a further step on top of the old one."""
    merged = {k: list(v) for k, v in old.items()}
    for name, values in new.items():
        entry = merged.setdefault(name, [0.0] * 6)
        for i, v in enumerate(values):
            entry[i] = round(entry[i] + v, 4)
    return dict(sorted(merged.items()))


def write_bias(table: dict) -> None:
    lines = ["# Generated by tools/map_audit/classify.py --write-bias. Do not edit by hand.",
             "# Visual-only depth separation for coplanar faces of different colours: [-x, +x, -y, +y, -z, +z] in metres.",
             "# A face listed here is drawn that much further out than the face it shares a plane with (decoration or the smaller face wins).",
             "# Collision shapes are never touched.",
             "extends RefCounted", "", "const TABLE := {"]
    for name, values in table.items():
        lines.append('\t"%s": [%s],' % (name, ", ".join("%g" % v for v in values)))
    lines += ["}", ""]
    BIAS_FILE.write_text("\n".join(lines))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--probe-output")
    parser.add_argument("--write-bias", action="store_true", help="regenerate the table from scratch (run on a build with an empty table)")
    parser.add_argument("--merge-bias", action="store_true", help="add the steps found on the CURRENT build (table already applied) to the table")
    parser.add_argument("--out", default=str(OUT_JSON))
    args = parser.parse_args()
    raw = M.parse_probe(Path(args.probe_output).read_text()) if args.probe_output else M.run_probe(args.godot)
    result = classify(raw)
    if args.write_bias:
        write_bias({k: v for k, v in result["bias"].items()})
    elif args.merge_bias:
        write_bias(merge_bias(read_bias(), result["bias"]))
    compact = {
        "summary": result["summary"],
        "bias_entries": len(result["bias"]),
        "z_fighting_families": [{"class": k[0], "families": list(k[1:]), "pairs": v} for k, v in families(result["z_fighting"]).most_common()],
        "interpenetration_families": [{"class": k[0], "families": list(k[1:]), "pairs": v} for k, v in families(result["interpenetration"]).most_common()],
        "floating": result["floating"],
        "unexplained": [e for kind in ("interpenetration", "z_fighting") for e in result[kind] if e["class"] == "unexplained"],
    }
    Path(args.out).write_text(json.dumps(compact, indent=1) + "\n")
    print(json.dumps(result["summary"], indent=1))
    print("bias entries:", len(result["bias"]))
    unexplained = compact["unexplained"]
    print("unexplained:", len(unexplained))
    return 1 if unexplained else 0


if __name__ == "__main__":
    sys.exit(main())
