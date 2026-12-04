#!/usr/bin/env python3
# =============================================================================
# LỊCH SỬ THAY ĐỔI (mới nhất ở trên)
# 2026-12-03: Chuẩn bị RL-06 (protocol §13.5: lỗi hạ tầng không được tính là
#             "không chạm"). Lần chạy có status khác "ok" trong runs.csv bị LOẠI
#             khỏi mọi thống kê RB-01 (first_hit, số test chạm, số lần chọn tay)
#             và in riêng kèm trạng thái. Lần chạy không có trong runs.csv vẫn
#             được tính nhưng có cảnh báo (không kiểm tra được trạng thái). Cảnh
#             báo khi hai CSV cùng nhóm trùng seed (trước đây file sau ghi đè
#             file trước mà không báo). Dòng tóm tắt in số seed hợp lệ / bị loại.
# 2026-12-03: RL-08/RL-09 (P-4, E-4). Nhóm theo (method, reward, dut_id).
#             Cảnh báo khi một nhóm trộn các lần chạy khác git_commit,
#             simulator_version, method_version, policy_params hoặc B (ví dụ
#             thư mục results/rl lẫn kết quả cũ và mới). Đọc runs.csv (nếu có)
#             để in tốc độ mô phỏng (chu kỳ/giây), thời gian mỗi test và số lần
#             chạy không kết thúc "ok" (lỗi hạ tầng, đếm riêng).
# 2026-10-24: Nhận thư mục hoặc mẫu *.csv và tự mở rộng (PowerShell trên Windows
#             không tự glob như bash). Bỏ qua file CSV rỗng/hỏng thay vì dừng.
# 2026-10-13: Tạo mới. Tổng hợp CSV của vòng lặp RL: theo từng policy, số test
#             tới lần chạm RB-01 đầu tiên (censored = NA nếu không chạm) và số
#             test chạm RB-01 trong ngân sách, qua các seed. Chỉ dùng thư viện chuẩn.
# =============================================================================
"""Dùng: python scripts/rl_summary.py results/rl
       python scripts/rl_summary.py "results/rl/*.csv"

Chỉ để kiểm tra vòng lặp với mục tiêu giả RB-01 — KHÔNG phải kết quả nghiên cứu.
Lần chạy có status khác "ok" trong runs.csv bị loại khỏi thống kê (protocol §13.5).
"""
import csv
import glob
import os
import statistics
import sys
from collections import defaultdict


PROV_COLS = ("git_commit", "simulator_version", "method_version", "policy_params")


def expand(args):
    out = []
    for a in args:
        if os.path.isdir(a):
            out += sorted(glob.glob(os.path.join(a, "*.csv")))
        elif any(c in a for c in "*?["):
            out += sorted(glob.glob(a))
        else:
            out.append(a)
    return [p for p in out if os.path.basename(p) != "runs.csv"]


def read_runs(paths):
    """runs.csv trong các thư mục chứa CSV: run_id -> dòng."""
    runs = {}
    for d in sorted({os.path.dirname(p) or "." for p in paths}):
        rp = os.path.join(d, "runs.csv")
        if not os.path.isfile(rp):
            continue
        with open(rp, newline="", encoding="utf-8") as f:
            for r in csv.DictReader(f):
                runs[r["run_id"]] = r
    return runs


def to_float(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


def main(paths):
    paths = expand(paths)
    if not paths:
        sys.exit("Không tìm thấy file CSV nào.")
    runs = defaultdict(dict)  # (method, reward_mode, dut_id) -> seed -> (first_hit, n_hit, n_tests, arm_counts)
    prov = defaultdict(lambda: defaultdict(set))  # key -> cột provenance -> {giá trị}
    cyc = defaultdict(dict)  # key -> seed -> (run_id, tổng chu kỳ)
    excluded = defaultdict(list)  # key -> [(seed, run_id, status)]: lỗi hạ tầng, không tính
    no_status = defaultdict(list)  # key -> [seed]: không có trong runs.csv
    src = defaultdict(dict)  # key -> seed -> đường dẫn CSV (phát hiện trùng seed)
    run_rows = read_runs(paths)
    for p in paths:
        try:
            with open(p, newline="", encoding="utf-8") as f:
                rows = list(csv.DictReader(f))
        except OSError as e:
            print(f"Bỏ qua {p}: {e}")
            continue
        if not rows or "rb01_hit" not in rows[0]:
            print(f"Bỏ qua {p}: rỗng hoặc không đúng định dạng")
            continue
        key = (rows[0]["method"], rows[0]["reward_mode"], rows[0].get("dut_id", "NA"))
        seed = rows[0]["seed"]
        run_id = rows[0].get("run_id", "NA")
        status = run_rows.get(run_id, {}).get("status")
        if status is not None and status != "ok":
            excluded[key].append((seed, run_id, status))
            continue
        if seed in src[key]:
            print(f"CẢNH BÁO: {p} trùng seed {seed} với {src[key][seed]} trong cùng nhóm;"
                  f" chỉ giữ file sau")
        src[key][seed] = p
        if status is None:
            no_status[key].append(seed)
        for c in PROV_COLS:
            prov[key][c].add(rows[0].get(c, "(không có cột)"))
        cyc[key][seed] = (rows[0]["run_id"],
                          sum(int(r["cycles"]) for r in rows if r.get("cycles", "").isdigit()))
        first = next((int(r["test_id"]) for r in rows if r["rb01_hit"] == "1"), None)
        n_hit = sum(r["rb01_hit"] == "1" for r in rows)
        arms = defaultdict(int)
        for r in rows:
            arms[r["arm_name"]] += 1
        runs[key][seed] = (first, n_hit, len(rows), arms)

    for key in sorted(set(runs) | set(excluded)):
        method, reward, dut = key
        seeds = runs.get(key, {})
        exc = excluded.get(key, [])
        if not seeds:
            print(f"== {method} / reward={reward} / dut={dut}: 0 seed hợp lệ")
            print(f"   LOẠI {len(exc)} lần chạy không ok (lỗi hạ tầng, protocol §13.5):"
                  f" {[(s, st) for s, _, st in exc]}")
            continue
        firsts = [v[0] for v in seeds.values()]
        hit_firsts = [x for x in firsts if x is not None]
        n_hits = [v[1] for v in seeds.values()]
        budget = max(v[2] for v in seeds.values())
        print(f"== {method} / reward={reward} / dut={dut}: {len(seeds)} seed hợp lệ, B={budget}"
              + (f", {len(exc)} lần chạy bị loại" if exc else ""))
        if exc:
            print(f"   LOẠI khỏi thống kê (status khác ok, lỗi hạ tầng, protocol §13.5):"
                  f" {[(s, st) for s, _, st in sorted(exc)]} -> chạy lại các seed này")
        if no_status.get(key):
            print(f"   CẢNH BÁO: seed {sorted(no_status[key])} không có trong runs.csv,"
                  f" không kiểm tra được trạng thái (vẫn tính)")
        mixed = {c: sorted(v) for c, v in prov[key].items() if len(v) > 1}
        if len({v[2] for v in seeds.values()}) > 1:
            mixed["B (số test)"] = sorted({str(v[2]) for v in seeds.values()})
        for c, vals in mixed.items():
            print(f"   CẢNH BÁO: các seed trộn {c} khác nhau: {vals} -> không gộp được")
        if not mixed:
            print("   provenance: " + ", ".join(f"{c}={next(iter(prov[key][c]))}" for c in PROV_COLS))
        print(f"   first_hit_test theo seed: {[('NA' if x is None else x) for x in firsts]}")
        if hit_firsts:
            print(f"   median first_hit (chỉ seed có chạm): {statistics.median(hit_firsts)}"
                  f"  | seed không chạm (censored): {firsts.count(None)}")
        print(f"   số test chạm RB-01 / B: mean={statistics.mean(n_hits):.1f}"
              f"  min={min(n_hits)}  max={max(n_hits)}")
        tot = defaultdict(int)
        for v in seeds.values():
            for a, c in v[3].items():
                tot[a] += c
        share = ", ".join(f"{a}:{c}" for a, c in sorted(tot.items()))
        print(f"   số lần chọn mỗi tay (cộng mọi seed): {share}")
        # E-4: chi phí đo được (cần runs.csv)
        matched = [(run_rows.get(rid), n_cyc, seeds[s][2]) for s, (rid, n_cyc) in cyc[key].items()]
        matched = [m for m in matched if m[0] is not None]
        if matched:
            good = [(to_float(m[0]["run_wall_s"]), to_float(m[0]["load_wall_s"]), m[1], m[2])
                    for m in matched if m[0].get("status") == "ok"]
            good = [g for g in good if g[0]]
            if good:
                tot_wall = sum(g[0] for g in good)
                tot_cyc = sum(g[2] for g in good)
                tot_tests = sum(g[3] for g in good)
                loads = [g[1] for g in good if g[1] is not None]
                line = (f"   chi phí ({len(good)} lần chạy ok): {tot_cyc / tot_wall:,.0f} chu kỳ/giây,"
                        f" {tot_wall / tot_tests * 1000:.1f} ms/test (chỉ phần chạy)")
                if loads:
                    line += f", nạp thiết kế trung bình {statistics.mean(loads):.1f} s"
                print(line)
        elif run_rows:
            print("   chi phí: không khớp được run_id với runs.csv")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
