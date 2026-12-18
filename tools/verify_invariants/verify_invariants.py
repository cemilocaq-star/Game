#!/usr/bin/env python3
"""One-command invariant check for the visual overhaul.

    python3 tools/verify_invariants/verify_invariants.py --godot /path/to/godot            # compare with baseline
    python3 tools/verify_invariants/verify_invariants.py --godot /path/to/godot --update   # (re)write the baseline

What must NOT change while art changes (compared against baseline/invariants.json):
  * skeleton: bone names + hierarchy (and rest-pose origins) of every soldier look
  * animations: clip names, lengths and track counts; face expression / channel / emote names
  * map collision: every CollisionShape3D (transform, shape, layer/mask) of the Citadel builder, full and base build
  * gameplay points: spawn positions, bomb-site positions, map size
  * network schema: every @rpc declaration (mode, transfer, channel, function name and parameters)

What must hold for any geometry (absolute rules, no baseline needed):
  * at most 4 skin influences per vertex, weights add up to 1, no unweighted vertex

Exit code 0 = all invariants hold, 1 = something changed or a rule broke, 2 = the tool itself could not run.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASELINE = ROOT / "baseline" / "invariants.json"
MARKER = "INVARIANT_JSON:"


def sha(value) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def run_probe(godot: str, timeout: int) -> dict:
    result = subprocess.run(
        [godot, "--headless", "--path", str(ROOT), "--script", "tools/verify_invariants/probe.gd"],
        cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout, text=True, errors="replace",
    )
    for line in result.stdout.splitlines():
        if line.startswith(MARKER):
            return json.loads(line[len(MARKER):])
    tail = "\n".join(result.stdout.splitlines()[-15:])
    raise RuntimeError(f"probe printed no {MARKER} line (exit {result.returncode}):\n{tail}")


RPC = re.compile(r"^@rpc\((?P<args>[^)]*)\)\s*$")
FUNC = re.compile(r"^(?:static\s+)?func\s+(?P<name>\w+)\s*\((?P<params>[^)]*)\)")


def network_schema() -> list[str]:
    """Every @rpc declaration plus the function signature that follows it, whitespace-normalised."""
    entries: list[str] = []
    for path in sorted((ROOT / "scripts").rglob("*.gd")):
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        for index, line in enumerate(lines):
            match = RPC.match(line.strip())
            if not match:
                continue
            annotation = re.sub(r"\s+", "", match.group("args"))
            for follow in lines[index + 1:index + 4]:
                func = FUNC.match(follow.strip())
                if func:
                    params = re.sub(r"\s+", "", func.group("params"))
                    entries.append(f"{path.relative_to(ROOT).as_posix()}|{annotation}|{func.group('name')}({params})")
                    break
            else:
                entries.append(f"{path.relative_to(ROOT).as_posix()}|{annotation}|<no function found>")
    entries.sort()
    return entries


def snapshot(probe: dict) -> dict:
    characters = {}
    for look, data in probe["characters"].items():
        characters[look] = {
            "skeleton": sha(data.get("bones")), "rest_pose": sha(data.get("rest")),
            "animations": sha(data.get("animations")), "bone_count": len(data.get("bones", [])),
            "clip_count": len(data.get("animations", [])),
        }
    return {
        "characters": characters,
        "face_and_emotes": sha(probe["face"]),
        "collision_full": probe["collision"]["full"],
        "collision_base": probe["collision"]["base"],
        "gameplay_points": probe["gameplay_points"]["sha256"],
        "network_schema": {"rpc_count": len(network_schema()), "sha256": sha(network_schema())},
    }


def weight_rules(probe: dict) -> list[tuple[str, bool, str]]:
    results = []
    for look, data in sorted(probe["characters"].items()):
        mesh = data.get("mesh")
        if not mesh:
            results.append((f"weights[{look}]", False, data.get("error", "no mesh")))
            continue
        ok = mesh["max_influences"] <= 4 and mesh["unweighted"] == 0 and abs(mesh["min_weight_sum"] - 1.0) < 0.01 and abs(mesh["max_weight_sum"] - 1.0) < 0.01
        detail = (f"influences<={mesh['max_influences']} unweighted={mesh['unweighted']} "
                  f"sum={mesh['min_weight_sum']}..{mesh['max_weight_sum']} tris={mesh['triangles']} verts={mesh['vertices']}")
        results.append((f"weights[{look}]", ok, detail))
    return results


def compare(current: dict, baseline: dict) -> list[tuple[str, bool, str]]:
    results: list[tuple[str, bool, str]] = []
    for look in sorted(set(current["characters"]) | set(baseline["characters"])):
        a, b = current["characters"].get(look), baseline["characters"].get(look)
        for key in ("skeleton", "rest_pose", "animations"):
            ok = a is not None and b is not None and a[key] == b[key]
            results.append((f"{key}[{look}]", ok, "same" if ok else f"changed ({b and b[key][:10]} -> {a and a[key][:10]})"))
    for key in ("face_and_emotes", "gameplay_points"):
        ok = current[key] == baseline[key]
        results.append((key, ok, "same" if ok else f"changed ({baseline[key][:10]} -> {current[key][:10]})"))
    for key in ("collision_full", "collision_base"):
        # Prefer the path-independent hash when the baseline carries one (see probe.gd `_geometry_lines`).
        field = "geometry_sha256" if "geometry_sha256" in baseline[key] else "sha256"
        ok = current[key][field] == baseline[key][field]
        results.append((key, ok, f"{current[key]['shapes']} shapes, same" if ok else
                        f"changed ({baseline[key]['shapes']} -> {current[key]['shapes']} shapes)"))
    ok = current["network_schema"]["sha256"] == baseline["network_schema"]["sha256"]
    results.append(("network_schema", ok, f"{current['network_schema']['rpc_count']} rpc, same" if ok else
                    f"changed ({baseline['network_schema']['rpc_count']} -> {current['network_schema']['rpc_count']} rpc)"))
    return results


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--update", action="store_true", help="write the current state as the new baseline")
    parser.add_argument("--baseline", default=str(BASELINE))
    parser.add_argument("--timeout", type=int, default=240)
    args = parser.parse_args()
    try:
        probe = run_probe(args.godot, args.timeout)
    except (RuntimeError, subprocess.TimeoutExpired, FileNotFoundError) as error:
        print(f"TOOL ERROR: {error}")
        return 2
    current = snapshot(probe)
    rules = weight_rules(probe)
    baseline_path = Path(args.baseline)
    if args.update:
        baseline_path.parent.mkdir(parents=True, exist_ok=True)
        baseline_path.write_text(json.dumps(current, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(f"baseline written: {baseline_path}")
        results = rules
    else:
        if not baseline_path.exists():
            print(f"TOOL ERROR: no baseline at {baseline_path}; run with --update on a known-good commit first")
            return 2
        results = compare(current, json.loads(baseline_path.read_text(encoding="utf-8"))) + rules
    failed = 0
    for name, ok, detail in results:
        failed += 0 if ok else 1
        print(f"{'PASS' if ok else 'FAIL'}: {name}: {detail}")
    print(f"{len(results) - failed}/{len(results)} invariant checks hold")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
