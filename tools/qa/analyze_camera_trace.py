#!/usr/bin/env python3
"""Compares camera_trace.csv files written by tools/qa/record_camera_run.gd (one per label) and writes a Markdown
table of the largest FOV / eye-height rates per situation plus a chart.

  python3 tools/qa/analyze_camera_trace.py OUT_DIR before=path/camera_trace.csv after=path/camera_trace.csv

The trace is sampled once per frame at 30 fps (fixed), so a "rate" is the step between two frames times 30.
"""
import csv
import sys
from pathlib import Path

FPS = 30.0
# name, start second, end second (the situations of the TIMELINE in record_camera_run.gd)
WINDOWS = [
    ("walk to sprint", 3.5, 5.5),
    ("sprint to walk", 6.0, 7.5),
    ("jump and landing", 7.5, 8.8),
    ("slide in and out", 9.5, 10.9),
    ("aim down sights (in)", 12.0, 13.0),
    ("aim down sights (out)", 13.5, 14.4),
    ("sprinting jump", 15.5, 17.0),
    ("dying while sprinting", 17.5, 19.0),
    ("respawn", 19.0, 21.0),
]


def load(path):
    with open(path, newline="") as handle:
        rows = list(csv.DictReader(handle))
    return {
        "t": [float(r["t"]) for r in rows],
        "fov": [float(r["fov"]) for r in rows],
        "eye": [float(r["eye_y"]) for r in rows],
    }


def window_stats(trace, start, end):
    idx = [i for i, t in enumerate(trace["t"]) if start <= t <= end]
    fov = [trace["fov"][i] for i in idx]
    eye = [trace["eye"][i] for i in idx]
    d_fov = [abs(fov[i] - fov[i - 1]) * FPS for i in range(1, len(fov))]
    d_eye = [abs(eye[i] - eye[i - 1]) * FPS for i in range(1, len(eye))]
    return {
        "fov_min": min(fov), "fov_max": max(fov),
        "fov_rate": max(d_fov) if d_fov else 0.0,
        "eye_rate": max(d_eye) if d_eye else 0.0,
    }


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    traces = {}
    for arg in sys.argv[2:]:
        label, path = arg.split("=", 1)
        traces[label] = load(path)
    labels = list(traces)
    lines = ["# Camera / FOV: largest rate of change per situation", "",
             "Measured on the recorded run (practice mode, Citadel, 960x540, fixed 30 fps). FOV rate in degrees per second,",
             "eye rate in metres per second, largest value between two consecutive frames inside the window.", ""]
    header = "| Situation | " + " | ".join(f"{l}: FOV range (deg)" for l in labels) + " | " + " | ".join(f"{l}: max FOV rate (deg/s)" for l in labels) + " | " + " | ".join(f"{l}: max eye rate (m/s)" for l in labels) + " |"
    lines += [header, "|" + "---|" * (1 + 3 * len(labels))]
    for name, start, end in WINDOWS:
        stats = {l: window_stats(traces[l], start, end) for l in labels}
        cells = [name]
        cells += [f"{stats[l]['fov_min']:.2f} .. {stats[l]['fov_max']:.2f}" for l in labels]
        cells += [f"{stats[l]['fov_rate']:.1f}" for l in labels]
        cells += [f"{stats[l]['eye_rate']:.2f}" for l in labels]
        lines.append("| " + " | ".join(cells) + " |")
    (out / "camera_rates.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))

    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, axes = plt.subplots(2, 1, figsize=(11, 6.5), sharex=True)
    colors = {"before": "#c0392b", "after": "#1f7a4d"}
    for label in labels:
        trace = traces[label]
        axes[0].plot(trace["t"], trace["fov"], label=label, color=colors.get(label), linewidth=1.8)
        axes[1].plot(trace["t"], trace["eye"], label=label, color=colors.get(label), linewidth=1.8)
    for name, start, end in WINDOWS:
        for axis in axes:
            axis.axvspan(start, end, color="#888", alpha=0.07)
        axes[0].text((start + end) / 2, 69.0, name.replace(" ", "\n", 1), ha="center", va="bottom", fontsize=6.5, color="#444")
    axes[0].set_ylabel("FOV (deg)")
    axes[1].set_ylabel("eye height (m)")
    axes[1].set_xlabel("time (s)")
    axes[0].set_title("First-person camera: FOV and eye height, before and after")
    axes[0].legend(loc="upper right")
    axes[0].grid(alpha=0.25)
    axes[1].grid(alpha=0.25)
    fig.tight_layout()
    fig.savefig(out / "camera_fov_eye.png", dpi=130)


if __name__ == "__main__":
    main()
