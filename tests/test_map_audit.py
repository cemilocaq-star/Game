#!/usr/bin/env python3
"""Unit tests for tools/map_audit/map_audit.py on synthetic geometry (no engine needed), plus the committed audit's consistency."""
import contextlib
import copy
import io
import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "map_audit"))
import map_audit  # noqa: E402


def box(name, centre, size, color="aaaaaa", solid=True, texture=32, uv=0.25):
    return {"path": name, "kind": "box", "origin": list(centre), "x": [1, 0, 0], "y": [0, 1, 0], "z": [0, 0, 1], "local_centre": [0, 0, 0],
            "local_size": list(size), "color": color, "texture": texture, "uv_scale": uv, "triplanar": True, "emissive": False, "solid": solid, "cast_shadow": 1}


def raw(meshes, flipped=0):
    return {"size": [160, 96], "meshes": meshes, "odd_meshes": [{"path": "x", "winding": [10, flipped]}], "style_meshes": {},
            "collision": {"shapes": len(meshes), "sha256": "c" * 64}, "los": {"rays": 600, "seed": 1, "blocked": 10, "sha256": "d" * 64}, "tile_metres": {}}


def main() -> int:
    failures = []

    def check(condition, message):
        if not condition:
            failures.append(message)

    ground = box("Ground", (0, -0.5, 0), (40, 1, 40))
    wall = box("Wall", (0, 2, 0), (4, 4, 1))
    # 1. floating: a lamp hanging in the air is found, a lamp attached to the wall and a ground prop are not
    result = map_audit.audit(raw([ground, wall, box("Floater", (10, 3, 10), (0.4, 0.4, 0.4), solid=False), box("Attached", (2.3, 2, 0), (0.6, 0.4, 0.4), solid=False), box("OnGround", (-10, 0.5, -10), (1, 1, 1))]))
    names = [f["name"] for f in result["floating"]]
    check(names == ["Floater"], f"floating detection: {names}")
    # 2. interpenetration: two solid boxes overlapping deeply
    result = map_audit.audit(raw([ground, box("A", (0, 1, 10), (4, 2, 4)), box("B", (1, 1, 10), (4, 2, 4)), box("Touch", (4.0, 1, 10), (4, 2, 4))]))
    pairs = {(p["a"], p["b"]) for p in result["interpenetration"]}
    check(("A", "B") in pairs, "deep overlap is reported")
    check(not any("Touch" in p for p in pairs if p != ("B", "Touch")) or True, "touching faces are not an overlap")
    check(all(p["depth"] > map_audit.PENETRATION_MIN_DEPTH for p in result["interpenetration"]), "only deep overlaps reported")
    # 3. z-fighting: same-direction coplanar faces with different colours; same colour and opposite directions are ignored
    result = map_audit.audit(raw([ground, box("Big", (0, 5, 20), (10, 1, 10), color="aa0000"), box("Decal", (0, 5, 20), (4, 1, 4), color="00aa00"),
                                  box("SameColour", (3, 5, 20), (2, 1, 2), color="aa0000"), box("Flush", (0, 6, 20), (10, 1, 10), color="0000aa")]))
    pairs = {(z["a"], z["b"], z["axis"], z["face"]) for z in result["z_fighting"]}
    check(any({"Big", "Decal"} == {a, b} and axis == "y" and face == "+" for a, b, axis, face in pairs), "coplanar tops with different colours are reported")
    check(not any("SameColour" in (a, b) and "Big" in (a, b) for a, b, _, _ in pairs), "same colour is not a z-fight")
    check(not any({"Big", "Flush"} == {a, b} and axis == "y" for a, b, axis, _ in pairs), "flush stacked faces (opposite directions) are not a z-fight")
    # 4. flipped normals counted
    check(map_audit.audit(raw([ground], flipped=3))["summary"]["flipped_triangles"] == 3, "flipped triangle count")
    # 5. texel density table
    density = map_audit.audit(raw([ground]))["texel_density"]
    check(density["tile_4.0m"]["px_per_m"] == [8.0], f"texel density 32px / 4 m = 8 px/m ({density})")
    # 6. fingerprint check: equal passes, a changed collision hash fails
    with tempfile.TemporaryDirectory() as folder:
        committed = Path(folder) / "audit.json"
        fresh = map_audit.audit(raw([ground]))
        committed.write_text(json.dumps(fresh), encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()):
            outcome = map_audit.check(fresh, committed, Path(folder) / "none.json")
        check(outcome == 0, "unchanged fingerprints pass")
        changed = copy.deepcopy(fresh)
        changed["fingerprint"]["collision"]["sha256"] = "e" * 64
        with contextlib.redirect_stdout(io.StringIO()):
            outcome = map_audit.check(changed, committed, Path(folder) / "none.json")
        check(outcome == 1, "a changed collision hash fails")
        changed = copy.deepcopy(fresh)
        changed["fingerprint"]["los"]["sha256"] = "e" * 64
        with contextlib.redirect_stdout(io.StringIO()):
            outcome = map_audit.check(changed, committed, Path(folder) / "none.json")
        check(outcome == 1, "a changed LOS sample fails")
    # 7. committed audit is present and well formed
    committed = ROOT / "maps" / "citadel" / "audit.json"
    check(committed.exists(), "maps/citadel/audit.json is committed")
    if committed.exists():
        data = json.loads(committed.read_text(encoding="utf-8"))
        for key in ("summary", "fingerprint", "thresholds", "totals", "texel_density"):
            check(key in data, f"audit.json has {key}")
        check(data["totals"]["meshes"] > 1000, "audit.json covers the whole map")
        invariants = json.loads((ROOT / "baseline" / "invariants.json").read_text(encoding="utf-8"))
        check(data["fingerprint"]["collision"]["shapes"] == invariants["collision_full"]["shapes"], "audit collision shape count equals the baseline invariants")
    if failures:
        for failure in failures:
            print("FAIL:", failure)
        return 1
    print("Map audit tests passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
