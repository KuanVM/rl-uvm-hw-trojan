#!/usr/bin/env python3
# =============================================================================
# LỊCH SỬ THAY ĐỔI (mới nhất ở trên)
# 2026-12-03: So thêm det_sva_bb, det_sva_gb (cột mới của W-09, PR #11) trong
#             các cột phản ứng của DUT; CSV cũ không có hai cột này vẫn đọc được.
# 2026-12-03: Tạo mới (RL-11, E-1). Kiểm tra common random numbers: hai lần
#             chạy (thường là hai policy cùng seed) mà ở cùng một test có cùng
#             stim_seed và cùng tay (action_id) thì phải nhận cùng stimulus
#             (stim_hash) và DUT phải phản ứng giống nhau (vì DUT được reset ở
#             đầu mỗi test). Chỉ dùng thư viện chuẩn.
# =============================================================================
"""Dùng: python scripts/crn_check.py results/crn
       python scripts/crn_check.py "results/crn/*.csv"

Đọc mọi CSV của vòng lặp RL (bỏ qua runs.csv và CSV không có cột stim_hash).
Ghép các dòng của các lần chạy KHÁC NHAU có cùng stim_seed:
  - cùng action_id  -> stim_hash và các cột phản ứng của DUT phải trùng nhau;
  - khác action_id  -> chỉ đếm, để biết stimulus có thật sự khác theo tay.
Thoát với mã 1 nếu có cặp cùng tay mà khác nhau.
"""
import csv
import glob
import os
import sys
from collections import defaultdict
from itertools import combinations

# Cột chỉ phụ thuộc stimulus của test và trạng thái DUT sau reset đầu test.
# (new_coverage_bins, total_bins_hit phụ thuộc lịch sử các test trước nên không so.)
DUT_COLS = ("cycles", "sim_time_ns", "rb01_hit", "detector_event", "max_wfull_run",
            "resets_seen", "resets_injected", "replayed_bursts",
            "det_sb_data", "det_sb_flag", "det_sb_hold",
            "det_sva_bb", "det_sva_gb")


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


def main(args):
    paths = expand(args)
    by_seed = defaultdict(list)  # stim_seed -> [(run_id, row)]
    n_runs = 0
    for p in paths:
        with open(p, newline="", encoding="utf-8") as f:
            rows = list(csv.DictReader(f))
        if not rows or "stim_hash" not in rows[0]:
            print(f"Bỏ qua {p}: rỗng hoặc không có cột stim_hash (bản trước RL-11)")
            continue
        n_runs += 1
        seen = set()
        for r in rows:
            if r["stim_seed"] in seen:
                print(f"CẢNH BÁO: {p} có hai test cùng stim_seed {r['stim_seed']}")
            seen.add(r["stim_seed"])
            by_seed[r["stim_seed"]].append((r["run_id"], r))
    if n_runs < 2:
        sys.exit("Cần ít nhất 2 lần chạy có cột stim_hash.")

    same_arm = same_arm_bad = diff_arm = diff_arm_same_hash = 0
    bad_examples = []
    for seed, lst in by_seed.items():
        for (ra, a), (rb, b) in combinations(lst, 2):
            if ra == rb:
                continue
            if a["action_id"] == b["action_id"]:
                same_arm += 1
                diffs = [c for c in ("stim_hash",) + DUT_COLS
                         if c in a and a[c] != b.get(c)]
                if diffs:
                    same_arm_bad += 1
                    if len(bad_examples) < 5:
                        bad_examples.append((ra, rb, a["test_id"], a["arm_name"],
                                             {c: (a[c], b.get(c)) for c in diffs}))
            else:
                diff_arm += 1
                if a["stim_hash"] == b["stim_hash"]:
                    diff_arm_same_hash += 1

    print(f"{n_runs} lần chạy, {len(by_seed)} giá trị stim_seed")
    print(f"Cặp cùng stim_seed, CÙNG tay : {same_arm}  -> khác nhau: {same_arm_bad}")
    print(f"Cặp cùng stim_seed, KHÁC tay : {diff_arm}  -> trùng stim_hash: {diff_arm_same_hash}")
    for ra, rb, t, arm, d in bad_examples:
        print(f"  KHÁC: test {t} tay {arm}: {ra} vs {rb}: {d}")
    if same_arm == 0:
        print("Không có cặp cùng tay để so: chạy thêm test hoặc thêm policy cùng seed.")
        return 0
    if same_arm_bad:
        print("KẾT LUẬN: CRN KHÔNG đạt (cùng seed, cùng tay mà stimulus hoặc DUT khác).")
        return 1
    print("KẾT LUẬN: CRN đạt (mọi cặp cùng seed, cùng tay đều trùng stimulus và phản ứng DUT).")
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1:]))
