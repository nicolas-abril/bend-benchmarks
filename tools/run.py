#!/usr/bin/env python3
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Builds every Bend program in this repository with a given bend2 checkout, runs it,
# and checks its output against the expected.txt next to it.
#
# usage: run.py BEND2_CHECKOUT [--set core|all] [--filter SUBSTRING] [--threads N]
#               [--gpu on|off] [--cc "cc -std=c11 -O3 -w"] [--time] [--keep DIR] [--record]
#               [--inputs DIR]
#   --set core      (default) only the programs listed in each suite's core.txt: one
#                   program per kind of work, for quick testing. A suite with no
#                   core.txt counts whole. --set all runs every program.
#   --list          print the selected programs and exit.
#   BEND2_CHECKOUT  a checkout of bendlang/bend (or a fork); bend2/main.ts is used.
#   --threads N     runtime threads (default 1); --gpu on|off (default off). On macOS
#                   --gpu on builds the Metal lane (-DBEND_METAL=1, Objective-C, Metal).
#   --time          also report instructions retired, cycles and peak memory
#                   (macOS /usr/bin/time -l).
#   --record        write expected.txt from the output where it is missing.
#   --inputs DIR    where the programs' input files are made (default
#                   ~/.cache/bend-benchmarks/inputs): a program with an args.txt
#                   beside it runs with those arguments, $INPUTS in them read as
#                   DIR/<suite>, after <suite>/inputs.sh DIR/<suite> has made the
#                   files (once a run; it keeps those already there).
# Prints one line per program: ok / DIFF / BUILD-FAIL / RUN-FAIL, and a summary.
import argparse, os, re, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def programs():
    out = []
    for dirpath, _, files in os.walk(ROOT):
        if "/.git" in dirpath or "/reference" in dirpath or "/tools" in dirpath \
                or dirpath.endswith("/lib") or "/lib/" in dirpath:
            continue
        for f in sorted(files):
            if f.endswith(".bend"):
                out.append(os.path.join(dirpath, f))
    return sorted(out)

def core_set():
    # <suite>/core.txt: one program path per line, relative to the suite directory
    # (for instance `fib/bend/fib.bend`); `#` starts a comment.
    keep = set()
    for suite in sorted(os.listdir(ROOT)):
        d = os.path.join(ROOT, suite)
        if not os.path.isdir(d) or suite.startswith(".") or suite in ("tools", "LICENSES"):
            continue
        f = os.path.join(d, "core.txt")
        if not os.path.exists(f):
            keep.add(suite + "/")
            continue
        for line in open(f):
            line = line.split("#", 1)[0].strip()
            if line:
                keep.add(os.path.join(suite, line))
    return keep

def selected(rel, core):
    return rel in core or any(k.endswith("/") and rel.startswith(k) for k in core)

def expected_for(path):
    d = os.path.dirname(path)
    for p in [os.path.join(d, "expected.txt"), os.path.join(os.path.dirname(d), "expected.txt")]:
        if os.path.exists(p):
            return p
    return None

# A program's arguments: args.txt beside it (one line, split at spaces), $INPUTS
# read as its suite's input directory, which <suite>/inputs.sh fills first.
def program_args(path, inputs, made):
    f = os.path.join(os.path.dirname(path), "args.txt")
    if not os.path.exists(f):
        return []
    suite = os.path.relpath(path, ROOT).split(os.sep)[0]
    d = os.path.join(inputs, suite)
    if suite not in made:
        sh = os.path.join(ROOT, suite, "inputs.sh")
        if os.path.exists(sh):
            subprocess.run(["sh", sh, d], check=True)
        made.add(suite)
    return [w.replace("$INPUTS", d) for w in open(f).read().split()]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("bend2")
    ap.add_argument("--set", default="core", choices=["core", "all"])
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--filter", default="")
    ap.add_argument("--threads", default="1")
    ap.add_argument("--gpu", default="off")
    ap.add_argument("--cc", default="cc -std=c11 -O3 -w")
    ap.add_argument("--time", action="store_true")
    ap.add_argument("--keep")
    ap.add_argument("--record", action="store_true")
    ap.add_argument("--inputs", default=os.path.expanduser("~/.cache/bend-benchmarks/inputs"))
    a = ap.parse_args()
    main_ts = os.path.join(os.path.abspath(a.bend2), "bend2", "main.ts")
    work = a.keep or tempfile.mkdtemp(prefix="bend-bench-")
    os.makedirs(work, exist_ok=True)
    tally = {}
    made = set()
    core = core_set() if a.set == "core" else None
    chosen = [p for p in programs() if a.filter in os.path.relpath(p, ROOT)
              and (core is None or selected(os.path.relpath(p, ROOT), core))]
    if a.list:
        print("\n".join(os.path.relpath(p, ROOT) for p in chosen))
        print(f"{len(chosen)} programs ({a.set})")
        return
    for p in chosen:
        rel = os.path.relpath(p, ROOT)
        stem = os.path.join(work, rel.replace("/", "__")[:-5])
        r = subprocess.run(["bun", main_ts, p, "-o", stem + ".c"], capture_output=True, text=True, cwd=os.path.dirname(p))
        if r.returncode != 0 or not os.path.exists(stem + ".c"):
            status = "BUILD-FAIL"
            print(f"{status:10} {rel}  {(r.stdout + r.stderr).strip().splitlines()[-1:] }")
            tally[status] = tally.get(status, 0) + 1
            continue
        cc = a.cc.split() + [stem + ".c", "-o", stem, "-lpthread", "-lm"]
        if a.gpu == "on" and sys.platform == "darwin":
            # the Metal lane is only built with BEND_METAL (the perf gate's build line)
            cc = a.cc.split() + ["-DBEND_METAL=1", "-x", "objective-c", "-fobjc-arc", stem + ".c",
                                 "-o", stem, "-lpthread", "-lm", "-framework", "Metal", "-framework", "Foundation"]
        r = subprocess.run(cc, capture_output=True, text=True)
        if r.returncode != 0:
            status = "BUILD-FAIL"
            print(f"{status:10} {rel}  cc: {r.stderr.strip().splitlines()[-1:]}")
            tally[status] = tally.get(status, 0) + 1
            continue
        cmd = [stem, "+RTS", "--threads", a.threads, "--gpu", a.gpu, "-RTS"] + program_args(p, a.inputs, made)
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
