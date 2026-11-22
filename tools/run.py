#!/usr/bin/env python3
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Builds every Bend program in this repository with a given bend2 checkout, runs it,
# and checks its output against the expected.txt next to it.
#
# usage: run.py BEND2_CHECKOUT [--filter SUBSTRING] [--threads N] [--gpu on|off]
#               [--cc "cc -std=c11 -O3 -w"] [--time] [--keep DIR] [--record]
#   BEND2_CHECKOUT  a checkout of bendlang/bend (or a fork); bend2/main.ts is used.
#   --threads N     runtime threads (default 1); --gpu on|off (default off).
#   --time          also report instructions retired, cycles and peak memory
#                   (macOS /usr/bin/time -l).
#   --record        write expected.txt from the output where it is missing.
# Prints one line per program: ok / DIFF / BUILD-FAIL / RUN-FAIL, and a summary.
import argparse, os, re, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def programs():
    out = []
    for dirpath, _, files in os.walk(ROOT):
        if "/.git" in dirpath or "/reference" in dirpath or "/tools" in dirpath:
            continue
        for f in sorted(files):
            if f.endswith(".bend"):
                out.append(os.path.join(dirpath, f))
    return sorted(out)

def expected_for(path):
    d = os.path.dirname(path)
    for p in [os.path.join(d, "expected.txt"), os.path.join(os.path.dirname(d), "expected.txt")]:
        if os.path.exists(p):
            return p
    return None

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("bend2")
    ap.add_argument("--filter", default="")
    ap.add_argument("--threads", default="1")
    ap.add_argument("--gpu", default="off")
    ap.add_argument("--cc", default="cc -std=c11 -O3 -w")
    ap.add_argument("--time", action="store_true")
    ap.add_argument("--keep")
    ap.add_argument("--record", action="store_true")
    a = ap.parse_args()
    main_ts = os.path.join(os.path.abspath(a.bend2), "bend2", "main.ts")
    work = a.keep or tempfile.mkdtemp(prefix="bend-bench-")
    os.makedirs(work, exist_ok=True)
    tally = {}
    for p in programs():
        rel = os.path.relpath(p, ROOT)
        if a.filter not in rel:
            continue
        stem = os.path.join(work, rel.replace("/", "__")[:-5])
        r = subprocess.run(["bun", main_ts, p, "-o", stem + ".c"], capture_output=True, text=True, cwd=os.path.dirname(p))
        if r.returncode != 0 or not os.path.exists(stem + ".c"):
            status = "BUILD-FAIL"
            print(f"{status:10} {rel}  {(r.stdout + r.stderr).strip().splitlines()[-1:] }")
            tally[status] = tally.get(status, 0) + 1
            continue
        r = subprocess.run(a.cc.split() + [stem + ".c", "-o", stem, "-lpthread", "-lm"], capture_output=True, text=True)
        if r.returncode != 0:
            status = "BUILD-FAIL"
            print(f"{status:10} {rel}  cc: {r.stderr.strip().splitlines()[-1:]}")
            tally[status] = tally.get(status, 0) + 1
            continue
        cmd = [stem, "+RTS", "--threads", a.threads, "--gpu", a.gpu, "-RTS"]
        if a.time:
            cmd = ["/usr/bin/time", "-l"] + cmd
        t0 = time.time()
        r = subprocess.run(cmd, capture_output=True, text=True)
        wall = time.time() - t0
        out = r.stdout.rstrip("\n")
        exp = expected_for(p)
        if r.returncode != 0:
            status = "RUN-FAIL"
        elif exp is None:
            if a.record:
                open(os.path.join(os.path.dirname(p), "expected.txt"), "w").write(out + "\n")
                status = "recorded"
            else:
                status = "no-expect"
        else:
            status = "ok" if out == open(exp).read().rstrip("\n") else "DIFF"
        extra = f"{wall:7.2f}s"
        if a.time:
            ins = re.search(r"(\d+)\s+instructions retired", r.stderr)
            cyc = re.search(r"(\d+)\s+cycles elapsed", r.stderr)
            rss = re.search(r"(\d+)\s+maximum resident set size", r.stderr)
            if ins and cyc and rss:
                extra += f"  {int(ins.group(1))/1e9:8.3f}G instr  {int(cyc.group(1))/1e9:7.3f}G cyc  {int(rss.group(1))/1e6:7.1f} MB"
        print(f"{status:10} {rel}  {extra}", flush=True)
        tally[status] = tally.get(status, 0) + 1
    print("summary:", ", ".join(f"{k} {v}" for k, v in sorted(tally.items())))
    sys.exit(0 if set(tally) <= {"ok", "recorded"} else 1)

main()
