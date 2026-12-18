"""Check rounded transcriptions only. Run with Python 3.8+."""
import csv
import math
from pathlib import Path

base = Path(__file__).resolve().parent
tables = {}
for path in sorted(base.glob("*.csv")):
    with path.open(encoding="utf-8-sig", newline="") as src:
        reader = csv.DictReader(src)
        rows = list(reader)
        assert rows and all(None not in r and None not in r.values() for r in rows), path
        tables[path.stem] = rows

s, = tables["result"]
a, = tables["setup"]
edges = tables["seams"]
checks = tables["sensitivity"]
freq = tables["winners_top8"]
assert int(a["fields"]) * int(a["z_layers"]) * int(a["frames_per_layer"]) == int(a["total_frames_derived"])
assert sum(int(r["n"]) for r in tables["focus"][1:]) == int(tables["focus"][0]["n"]) == 118
assert len(edges) == int(s["total_seams"]) == 6
for j, e in enumerate(edges, 1):
    assert e["seam"] == f"F{j}/F{j+1}"
    rms = math.hypot(float(e["rms_x_mrad"]), float(e["rms_y_mrad"]))
    assert abs(rms - float(e["rms_xy_mrad"])) < .00013, e
    assert int(e["above_p95"]) == (float(e["rms_xy_mrad"]) > float(e["sim_p95_mrad"]))
    assert int(e["fixed_crosses"]) == (3 <= j < 7)
assert sum(int(e["above_p95"]) for e in edges) == int(s["review_seams"]) == 4
counts = [int(e["n_fit"]) for e in edges]
assert sum(counts) == int(checks[0]["n"]) == int(checks[3]["n"]) == 29
assert math.prod(counts) == int(checks[1]["n"]) == int(checks[2]["n"]) == 10800
for i, key in [(0, "max_abs_omit_mrad"), (3, "max_abs_swap_mrad")]:
    assert max(float(e[key]) for e in edges) == float(checks[i]["max_abs_change_mrad"])
m, = [r for r in tables["methods"] if r["method"] == "ESF" and r["design"] == "independent"]
assert int(m["A1_pass"]) + int(m["A2_pass"]) - sum(counts) == int(s["points"])
assert math.comb(int(s["points"]), 2) == 3081
for key in ("T_mrad", "points", "worst_a", "worst_b", "span_x_mm", "span_y_mm"):
    assert m[key] == s[key]
for r in freq:
    assert abs(float(r["frequency_pct"]) * int(s["n_draws"]) / 100 - int(r["count_derived"])) < 1e-6
assert sum(int(r["count_derived"]) for r in freq) == 3454
assert float(freq[0]["frequency_pct"]) == float(s["same_pair_pct"])
u = float(s["u_cond_mrad"])
assert abs(float(s["k"]) * u - float(s["U_cond_mrad"])) < .000051
shift = float(s["fixed_draw_shift_mrad"]) + float(s["selection_gain_mrad"])
assert abs(shift - float(s["draw_mean_shift_mrad"])) < .00011
assert abs(float(s["mean_mrad"]) - float(s["T_mrad"]) - shift) < .00016
print(f'{len(tables)} tables OK. Joint RMS / u = {float(checks[2]["rms_change_mrad"]) / u:.2%}')
