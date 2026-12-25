#!/usr/bin/env python3
"""Compare two outputs of tools/qa/measure_match_render.gd (lines 'RENDER <profile> <TIER> <view> draws=.. primitives=..').
Prints per-view deltas and the per-tier worst case; exit 1 when a Mobile tier (LOW/MEDIUM on phone) grows beyond --limit percent
in draws or primitives. Usage: compare_render.py BASE.txt NEW.txt [--limit 5] [--profile phone]"""
import argparse, re, sys

PATTERN = re.compile(r"RENDER (\w+) (LOW|MEDIUM|HIGH) (\w+)(?: (occlusion_off))? draws=(\d+) primitives=(\d+)")


def load(path):
    data = {}
    for line in open(path, encoding="utf-8"):
        m = PATTERN.match(line)
        if m and not m[4]:
            data[(m[1], m[2], m[3])] = (int(m[5]), int(m[6]))
    return data


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("base"); ap.add_argument("new")
    ap.add_argument("--limit", type=float, default=5.0)
    ap.add_argument("--profile", default="phone")
    args = ap.parse_args()
    base, new = load(args.base), load(args.new)
    worst = {}
    for key in sorted(base):
        if key not in new:
            continue
        dd = (new[key][0] / base[key][0] - 1) * 100
        dp = (new[key][1] / base[key][1] - 1) * 100
        print("%-8s %-6s %-12s draws %4d -> %4d (%+5.1f%%)  prims %7d -> %7d (%+5.1f%%)" % (key + base[key][:1] + new[key][:1] + (dd,) + base[key][1:] + new[key][1:] + (dp,)) if False else
              "%-8s %-6s %-12s draws %4d -> %4d (%+5.1f%%)  prims %7d -> %7d (%+5.1f%%)" % (key[0], key[1], key[2], base[key][0], new[key][0], dd, base[key][1], new[key][1], dp))
        t = (key[0], key[1])
        w = worst.setdefault(t, [-999.0, -999.0])
        w[0] = max(w[0], dd); w[1] = max(w[1], dp)
    failed = False
    # The gate is the SUM over the six fixed views (the whole scene mix); the worst single view is printed as information because the
    # sparse wall-facing view (23k primitives) turns a few hundred triangles into several percent.
    totals = {}
    for key in base:
        if key in new:
            t = totals.setdefault((key[0], key[1]), [0, 0, 0, 0])
            t[0] += base[key][0]; t[1] += new[key][0]; t[2] += base[key][1]; t[3] += new[key][1]
    for (profile, tier), (dd, dp) in sorted(worst.items()):
        gate = tier in ("LOW", "MEDIUM") and profile == args.profile
        b0, n0, b1, n1 = totals[(profile, tier)]
        sd, sp = (n0 / b0 - 1) * 100, (n1 / b1 - 1) * 100
        bad = gate and (sd > args.limit or sp > args.limit)
        failed |= bad
        print("WORST %-8s %-6s worst-view draws %+5.1f%% prims %+5.1f%% | TOTAL draws %+5.1f%% prims %+5.1f%%  %s" % (profile, tier, dd, dp, sd, sp, ("FAIL (> %.1f%%)" % args.limit) if bad else ("ok" if gate else "(not gated)")))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
