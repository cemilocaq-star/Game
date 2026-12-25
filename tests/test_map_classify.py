#!/usr/bin/env python3
"""Unit tests for tools/map_audit/classify.py on synthetic geometry: every finding gets a class and a rule, visible
z-fights get a bias that puts the right face on top, and the committed findings leave nothing unexplained."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "map_audit"))
sys.path.insert(0, str(ROOT / "tests"))
import classify  # noqa: E402
from test_map_audit import box, raw  # noqa: E402


def main() -> int:
    failures = []

    def check(condition, message):
        if not condition:
            failures.append(message)

    ground = box("Ground", (0, -0.5, 0), (60, 1, 60), color="888888")
    wall = box("Wall", (0, 2, 0), (10, 4, 1), color="aa6644")
    # a band sits flush in the wall's +z face plane but is smaller and a different colour -> the band must win
    band = box("Band", (0, 3.5, 0), (4, 0.4, 1), color="337799", solid=False)
    out = classify.classify(raw([ground, wall, band]))
    z = out["z_fighting"]
    check(len(z) >= 1 and all(e["class"] == "bug" for e in z), f"flush band is a visible z-fight: {z}")
    check("Band" in out["bias"] and "Wall" not in out["bias"], f"the band (smaller, decoration) is pushed out, not the wall: {out['bias']}")
    check(max(out["bias"]["Band"]) == classify.BIAS_STEP_M, "one level = one step")
    # same colour -> nothing flickers
    same = box("Band", (0, 3.5, 0), (4, 0.4, 1), color="aa6644", solid=False)
    out = classify.classify(raw([ground, wall, same]))
    check(not out["z_fighting"], "identical colours are not reported at all")
    # nearly the same colour -> reported, classed as same_look
    near = box("Band", (0, 3.5, 0), (4, 0.4, 1), color="ab6745", solid=False)
    out = classify.classify(raw([ground, wall, near]))
    check(out["z_fighting"] and all(e["class"] == "false-positive" and "same_look" in e["rule"] for e in out["z_fighting"]), "near-identical colours are same_look")
    # covered by a third box -> hidden
    cover = box("Cover", (0, 3.5, 0.9), (6, 1.0, 1.2), color="445566")
    out = classify.classify(raw([ground, wall, band, cover]))
    front = [e for e in out["z_fighting"] if e["axis"] == "z" and e["face"] == "+" and {e["a"], e["b"]} == {"Wall", "Band"}]
    check(front and all(e["class"] == "false-positive" and "hidden" in e["rule"] for e in front), f"the +z face covered from outside is hidden: {front}")
    # a prism's bounding box is not a face
    prism = dict(band)
    prism["kind"] = "prism"
    out = classify.classify(raw([ground, wall, prism]))
    check(all("not_flat" in e["rule"] for e in out["z_fighting"]), "non-box shapes are not_flat")
    # floating
    out = classify.classify(raw([ground, wall, box("Bell", (10, 6, 10), (1, 1, 1), solid=False)]))
    check([f["name"] for f in out["floating"]] == ["Bell"] and out["floating"][0]["class"] == "bug", "floating piece is a bug")
    # interpenetration: seam, embedded, deep-and-hidden
    out = classify.classify(raw([ground, box("A", (0, 1, 10), (4, 2, 1)), box("B", (1.8, 1, 10), (1, 2, 4))]))
    check(all(e["class"] == "intentional" for e in out["interpenetration"]) and out["interpenetration"], "wall seam is intentional")
    out = classify.classify(raw([ground, box("Big", (0, 2, 10), (6, 4, 6)), box("Small", (0, 2, 10), (2, 2, 2))]))
    check(out["interpenetration"] and "inside the larger" in out["interpenetration"][0]["rule"], "embedded box is intentional")
    # merging a second pass adds to the first
    merged = classify.merge_bias({"A": [0, 0.02, 0, 0, 0, 0]}, {"A": [0, 0.02, 0, 0, 0, 0], "B": [0, 0, 0, 0.02, 0, 0]})
    check(merged["A"][1] == 0.04 and merged["B"][3] == 0.02, "merge adds steps")
    # committed state
    findings = json.loads((ROOT / "maps" / "citadel" / "findings.json").read_text())
    check(findings["unexplained"] == [], "committed findings have no unexplained entry")
    check(findings["summary"]["z_fighting"].get("bug", 0) == 0, "committed findings have no visible z-fight left")
    check(findings["summary"]["floating"].get("bug", 0) == 0 and not findings["floating"], "committed findings have no floating piece")
    if failures:
        for failure in failures:
            print("FAIL:", failure)
        return 1
    print("Map classify tests passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
