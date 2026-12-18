#!/usr/bin/env python3
"""Static visual audit of a map (IP-4). Read-only: the engine probe builds the map in memory and this script analyses the geometry.

  python3 tools/map_audit/map_audit.py --godot /path/to/godot                 # writes maps/citadel/audit.json
  python3 tools/map_audit/map_audit.py --godot ... --check                    # fails if collision/LOS fingerprints differ from the committed audit
  python3 tools/map_audit/map_audit.py --probe-output raw.txt                 # analyse a saved probe run

What it reports (thresholds are at the top of the file and are written into the JSON):
  floating            meshes with their underside above the ground that touch nothing else (6 cm contact tolerance)
  interpenetration    solid boxes that overlap by more than 15 cm along their shallowest axis (decoration pushed into walls is
                      common and often intended: reported with both names so a human can judge, never auto-fixed)
  z_fighting          axis-aligned boxes that share a face plane (<3 mm), face the same way, overlap, and have different colours
  scale               extreme sizes (thinner than 1 cm, longer than 100 m)
  texel_density       texture pixels per metre per surface kind (map textures are 32 px tiles with world-space triplanar UVs)
  flipped_normals     triangles whose winding disagrees with their stored normal (custom meshes only; primitives are engine-built)
  collision/los       fingerprint of every collision shape and of 600 fixed physics rays, so a visual change can prove it left
                      collision untouched
Exit codes: 0 ok, 1 fingerprint mismatch / failed check, 2 tool error.
"""
import argparse
import json
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
CONTACT_TOLERANCE = 0.06
GROUND_CLEARANCE = 0.25
PENETRATION_MIN_DEPTH = 0.15
COPLANAR_TOLERANCE = 0.003
COPLANAR_MIN_AREA = 0.01
THIN_LIMIT = 0.01
HUGE_LIMIT = 100.0
TEXEL_DENSITY_TARGET = (4.0, 64.0)  # px/m band considered readable for a pixel-art low-poly look
TOP = 40  # offenders kept per category


def run_probe(godot: str) -> dict:
    process = subprocess.run([godot, "--headless", "--path", str(ROOT), "--script", "tools/map_audit/audit_probe.gd"],
                             capture_output=True, text=True, timeout=300)
    return parse_probe(process.stdout + process.stderr)


def parse_probe(text: str) -> dict:
    for line in text.splitlines():
        if line.startswith("MAP_AUDIT_JSON:"):
            return json.loads(line[len("MAP_AUDIT_JSON:"):])
    raise RuntimeError("probe printed no MAP_AUDIT_JSON line:\n" + text[-1500:])


def boxes_of(meshes):
    """World AABBs for every mesh whose basis is axis aligned (rotated pieces such as ramps are counted but skipped)."""
    names, lo, hi, idx, skipped = [], [], [], [], 0
    for i, m in enumerate(meshes):
        basis = np.array([m["x"], m["y"], m["z"]], dtype=float)  # rows = basis columns
        lengths = np.linalg.norm(basis, axis=1)
        aligned = all(np.max(np.abs(basis[k])) > 0.999 * lengths[k] for k in range(3)) if np.all(lengths > 1e-6) else False
        if not aligned:
            skipped += 1
            continue
        centre = np.array(m["origin"]) + basis.T @ np.array(m["local_centre"])
        half = 0.5 * np.abs(basis.T) @ np.array(m["local_size"])
        names.append(m["path"])
        lo.append(centre - half)
        hi.append(centre + half)
        idx.append(i)
    return names, np.array(lo), np.array(hi), idx, skipped


def stem(name: str) -> str:
    """'BandS8_C/@MeshInstance3D@626' -> 'Band' : the author's piece family, without side, index or engine suffix."""
    base = re.sub(r"/@.*$", "", name)
    base = re.sub(r"_(C|B|R|CB|CR)$", "", base)
    return re.sub(r"[-0-9]+$|[NSEW]{1,2}$", "", base) or base


def families(pairs, top=15):
    counts = Counter(tuple(sorted((stem(p["a"]), stem(p["b"])))) for p in pairs)
    return [{"families": list(k), "pairs": v} for k, v in counts.most_common(top)]


def audit(raw: dict) -> dict:
    meshes = raw["meshes"]
    names, lo, hi, idx, skipped = boxes_of(meshes)
    n = len(names)
    colors = [meshes[i]["color"] for i in idx]
    solid = np.array([meshes[i]["solid"] for i in idx])
    emissive = [meshes[i]["emissive"] for i in idx]
    size = hi - lo

    # floating: touching = expanded AABB intersects another AABB
    floating = []
    expanded_lo, expanded_hi = lo - CONTACT_TOLERANCE, hi + CONTACT_TOLERANCE
    for i in range(n):
        if lo[i][1] <= GROUND_CLEARANCE:
            continue
        overlap = np.all(expanded_lo[i] <= hi, axis=1) & np.all(expanded_hi[i] >= lo, axis=1)
        overlap[i] = False
        if not overlap.any():
            floating.append({"name": names[i], "bottom_y": round(float(lo[i][1]), 3), "size": [round(float(v), 3) for v in size[i]], "emissive": emissive[i]})
    floating.sort(key=lambda e: -e["bottom_y"])

    # interpenetration (solid vs solid)
    pen = []
    solid_ids = np.where(solid)[0]
    for a_pos, a in enumerate(solid_ids):
        others = solid_ids[a_pos + 1:]
        if others.size == 0:
            continue
        inter = np.minimum(hi[a], hi[others]) - np.maximum(lo[a], lo[others])
        depth = inter.min(axis=1)
        hits = np.where(depth > PENETRATION_MIN_DEPTH)[0]
        for h in hits:
            b = others[h]
            volume = float(np.prod(inter[h]))
            pen.append({"a": names[a], "b": names[b], "depth": round(float(depth[h]), 3), "volume": round(volume, 3)})
    pen.sort(key=lambda e: -e["volume"])

    # z-fighting: same-direction coplanar faces that overlap, different colours
    buckets = defaultdict(list)
    for i in range(n):
        for axis in range(3):
            buckets[(axis, 1, round(float(hi[i][axis]) / COPLANAR_TOLERANCE))].append(i)
            # undersides that rest on the ground are never seen
            if not (axis == 1 and lo[i][1] <= GROUND_CLEARANCE * 0.1):
                buckets[(axis, -1, round(float(lo[i][axis]) / COPLANAR_TOLERANCE))].append(i)
    zfight, seen = [], set()
    for (axis, sign, _), members in buckets.items():
        if len(members) < 2:
            continue
        u, v = [k for k in range(3) if k != axis]
        for ai in range(len(members)):
            for bi in range(ai + 1, len(members)):
                a, b = members[ai], members[bi]
                plane_a = hi[a][axis] if sign > 0 else lo[a][axis]
                plane_b = hi[b][axis] if sign > 0 else lo[b][axis]
                if abs(plane_a - plane_b) > COPLANAR_TOLERANCE or colors[a] == colors[b]:
                    continue
                w = min(hi[a][u], hi[b][u]) - max(lo[a][u], lo[b][u])
                h = min(hi[a][v], hi[b][v]) - max(lo[a][v], lo[b][v])
                if w <= 0 or h <= 0 or w * h < COPLANAR_MIN_AREA:
                    continue
                key = (min(a, b), max(a, b), axis, sign)
                if key in seen:
                    continue
                seen.add(key)
                zfight.append({"a": names[a], "b": names[b], "axis": "xyz"[axis], "face": "+" if sign > 0 else "-", "area": round(float(w * h), 3), "y": round(float(plane_a), 3) if axis == 1 else None})
    zfight.sort(key=lambda e: -e["area"])

    # scale
    thin = [{"name": names[i], "size": [round(float(v), 4) for v in size[i]]} for i in range(n) if size[i].min() < THIN_LIMIT]
    huge = [{"name": names[i], "size": [round(float(v), 1) for v in size[i]]} for i in range(n) if size[i].max() > max(HUGE_LIMIT, max(raw["size"]) + 2.0)]

    # texel density per colour-kind (world triplanar: px/m = texture px * uv_scale)
    density = defaultdict(lambda: {"count": 0, "px_per_m": set(), "not_triplanar": 0})
    for m in meshes:
        if m["texture"] <= 0:
            density["untextured"]["count"] += 1
            continue
        key = "tile_%.1fm" % (1.0 / m["uv_scale"] if m["uv_scale"] else 0.0)
        entry = density[key]
        entry["count"] += 1
        entry["px_per_m"].add(round(m["texture"] * m["uv_scale"], 2))
        if not m["triplanar"]:
            entry["not_triplanar"] += 1
    density_out = {k: {"count": v["count"], "px_per_m": sorted(v["px_per_m"]), "not_triplanar": v["not_triplanar"]} for k, v in sorted(density.items())}
    outside_band = [k for k, v in density_out.items() if v["px_per_m"] and not all(TEXEL_DENSITY_TARGET[0] <= d <= TEXEL_DENSITY_TARGET[1] for d in v["px_per_m"])]

    # flipped normals (custom meshes only)
    checked = sum(m["winding"][0] for m in raw["odd_meshes"]) + sum(v["winding"][0] for v in raw["style_meshes"].values())
    flipped = sum(m["winding"][1] for m in raw["odd_meshes"]) + sum(v["winding"][1] for v in raw["style_meshes"].values())

    return {
        "map": "citadel",
        "tool": "tools/map_audit/map_audit.py",
        "thresholds": {"contact_tolerance_m": CONTACT_TOLERANCE, "ground_clearance_m": GROUND_CLEARANCE, "penetration_min_depth_m": PENETRATION_MIN_DEPTH,
                       "coplanar_tolerance_m": COPLANAR_TOLERANCE, "thin_limit_m": THIN_LIMIT, "huge_limit_m": HUGE_LIMIT, "texel_density_band_px_per_m": list(TEXEL_DENSITY_TARGET)},
        "totals": {"meshes": len(meshes), "by_kind": dict(Counter(m["kind"] for m in meshes)), "analysed_axis_aligned": n, "skipped_rotated": skipped, "solid_meshes": int(solid.sum())},
        "summary": {"floating": len(floating), "interpenetration_pairs": len(pen), "z_fighting_pairs": len(zfight), "thin": len(thin), "huge": len(huge),
                    "flipped_triangles": flipped, "triangles_checked_for_winding": checked, "texel_density_outside_band": outside_band},
        "z_fighting_families": families(zfight), "interpenetration_families": families(pen),
        "floating": floating[:TOP], "interpenetration": pen[:TOP], "z_fighting": zfight[:TOP], "thin": thin[:TOP], "huge": huge[:TOP],
        "texel_density": density_out,
        "fingerprint": {"collision": raw["collision"], "los": raw["los"]},
    }


def check(fresh: dict, committed_path: Path, baseline_invariants: Path) -> int:
    failures = []
    if committed_path.exists():
        committed = json.loads(committed_path.read_text(encoding="utf-8"))
        for key in ("collision", "los"):
            # Collision compares the path-independent geometry hash when the committed audit has one: the path hash
            # changes whenever a decoration node renumbers an auto-named sibling, with no shape changed.
            field = "geometry_sha256" if key == "collision" and "geometry_sha256" in committed["fingerprint"][key] else "sha256"
            if committed["fingerprint"][key].get(field) != fresh["fingerprint"][key].get(field):
                failures.append(f"{key} fingerprint ({field}) differs from {committed_path.name}")
    else:
        failures.append(f"{committed_path} is missing")
    if baseline_invariants.exists():
        expected = json.loads(baseline_invariants.read_text(encoding="utf-8"))
        # the invariants fingerprint uses another line format, so only the shape count is comparable here
        expected_shapes = expected.get("collision_full", {}).get("shapes")
        if expected_shapes is not None and expected_shapes != fresh["fingerprint"]["collision"]["shapes"]:
            failures.append(f"collision shape count {fresh['fingerprint']['collision']['shapes']} != baseline {expected_shapes}")
    if fresh["summary"]["flipped_triangles"]:
        failures.append(f"{fresh['summary']['flipped_triangles']} triangles with flipped normals")
    for failure in failures:
        print("FAIL:", failure)
    if not failures:
        print("map audit check: collision + LOS fingerprints unchanged, no flipped normals")
    return 1 if failures else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--probe-output", help="analyse a saved probe output instead of running the engine")
    parser.add_argument("--out", default=str(ROOT / "maps" / "citadel" / "audit.json"))
    parser.add_argument("--check", action="store_true", help="compare fingerprints with the committed audit instead of writing it")
    args = parser.parse_args()
    try:
        raw = parse_probe(Path(args.probe_output).read_text(encoding="utf-8")) if args.probe_output else run_probe(args.godot)
    except Exception as error:  # noqa: BLE001 - report any probe failure as a tool error
        print("tool error:", error, file=sys.stderr)
        return 2
    result = audit(raw)
    s = result["summary"]
    print(f"meshes {result['totals']['meshes']} (analysed {result['totals']['analysed_axis_aligned']}, rotated skipped {result['totals']['skipped_rotated']}) | "
          f"floating {s['floating']} | interpenetration {s['interpenetration_pairs']} | z-fighting {s['z_fighting_pairs']} | thin {s['thin']} | huge {s['huge']} | flipped {s['flipped_triangles']}/{s['triangles_checked_for_winding']}")
    if args.check:
        return check(result, Path(args.out), ROOT / "baseline" / "invariants.json")
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(result, indent=1) + "\n", encoding="utf-8")
    print("wrote", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
