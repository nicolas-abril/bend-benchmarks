#!/usr/bin/env python3
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Rebuilds the tree from its upstream sources and puts an origin header at the
# top of every source file. Data files (expected.txt, bench.json, READMEs) get
# no header; their origin is in the ORIGIN.md of their directory.
#
# usage: import.py SRC OUT
#   SRC holds: bench/runtime and bench/perceus (from bendlang/bend and
#   nicolas-abril/bend, see BEND_COMMIT and PERCEUS_COMMIT), pgo/bench/pgo-queens/respell
#   (QUEENS_COMMIT), koru (a clone of korulang/koru-benchmarks at KORU_COMMIT),
#   koka (a sparse clone of koka-lang/koka at KOKA_COMMIT with test/bench), and
#   LICENSE.{bend,koru,osprey,koka}.
import os, shutil, sys

SRC, OUT = sys.argv[1], sys.argv[2]
BEND_COMMIT = "0e2f38f759cc830849e489307f3d256a7d148288"
PERCEUS_COMMIT = "50e89cd68dabcce9cf82ae2c73c0bcc598f75856"
QUEENS_COMMIT = "e4ee4bcb2623fb406b5704f92291dca8e63e5d92"
KORU_COMMIT = "f849143"
OSPREY_COMMIT = "79989f21317785b7e7870968a1facaf0a50bea13"
KOKA_COMMIT = "b66091b2a5a7ea20c5ed9498ad1e1f03caee9589"
PERCEUS = ["rbtree", "rbtree-ck", "deriv", "cfold", "nqueens"]
OSPREY_LANGS = {"osp", "rs", "c", "ml", "hs"}

LINE = {"bend": "#", "py": "#", "sh": "#", "mojo": "#",
        "c": "//", "h": "//", "cpp": "//", "rs": "//", "ts": "//", "js": "//",
        "swift": "//", "java": "//", "kk": "//", "odin": "//", "c3": "//", "osp": "//",
        "hs": "--", "lean": "--"}

def header(ext, lines):
    if ext == "ml":
        return "(* " + "\n   ".join(lines) + " *)\n"
    c = LINE[ext]
    return "".join(f"{c} {l}\n" if l else f"{c}\n" for l in lines)

def put(src, dst, lines):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    ext = dst.rsplit(".", 1)[-1]
    text = open(src, encoding="utf-8").read()
    if ext not in LINE and ext != "ml":
        open(dst, "w", encoding="utf-8").write(text)
        return
    h = header(ext, lines)
    if text.startswith("#!"):
        first, rest = text.split("\n", 1)
        text = first + "\n" + h + rest
    else:
        text = h + "\n" + text
    open(dst, "w", encoding="utf-8").write(text)

def origin_md(dir_, body):
    os.makedirs(dir_, exist_ok=True)
    open(os.path.join(dir_, "ORIGIN.md"), "w").write(body.strip() + "\n")

if os.path.exists(OUT + "/LICENSES"):
    shutil.rmtree(OUT + "/LICENSES")
os.makedirs(OUT + "/LICENSES")
for a, b in [("bend", "bend-Apache-2.0"), ("koru", "koru-benchmarks-MIT"),
             ("osprey", "osprey-MIT"), ("koka", "koka-Apache-2.0")]:
    shutil.copy(f"{SRC}/LICENSE.{a}", f"{OUT}/LICENSES/{b}")

# Bend's own runtime benches and their twins
rt = f"{SRC}/bench/runtime"
for name in sorted(os.listdir(rt)):
    if name.startswith("_"):
        continue
    for f in sorted(os.listdir(f"{rt}/{name}")):
        put(f"{rt}/{name}/{f}", f"{OUT}/bend-runtime/{name}/{f}", [
            f"Origin: bendlang/bend @ {BEND_COMMIT[:10]}, bench/runtime/{name}/{f}",
            "Licence: Apache-2.0 (LICENSES/bend-Apache-2.0)",
            "Copied unchanged apart from this header."])
origin_md(f"{OUT}/bend-runtime", f"""
# Origin

Bend's own runtime bench suite: `bench/runtime/` of https://github.com/bendlang/bend
at commit {BEND_COMMIT}, the 17 programs the perf gate grades. Each directory holds
the Bend program (`main.bend`) and its twins in C, TypeScript and Lean, all written
by the Bend authors. Apache-2.0. `expected.txt` is this repository's, recorded from
the Bend program's own output at the size it runs with no arguments.
""")

# The Osprey compute kernels: references from Osprey, Bend ports from koru-benchmarks
ok = f"{SRC}/koru/suites/osprey-compute-kernels"
for name in sorted(os.listdir(f"{ok}/reference/cases")):
    base = f"{OUT}/osprey/{name}"
    for kind in ["bend", "bend-par"]:
        p = f"{ok}/{kind}/{name}/{name}.bend"
        if os.path.exists(p):
            put(p, f"{base}/{kind}/{name}.bend", [
                f"Origin: korulang/koru-benchmarks @ {KORU_COMMIT}, suites/osprey-compute-kernels/{kind}/{name}/{name}.bend",
                "Licence: MIT (LICENSES/koru-benchmarks-MIT)",
                "A Bend port written by the koru-benchmarks authors (for bend 2.0.5).",
                "Copied unchanged apart from this header."])
    for f in sorted(os.listdir(f"{ok}/reference/cases/{name}")):
        ext = f.rsplit(".", 1)[-1]
        if ext in ("txt", "json"):
            shutil.copy(f"{ok}/reference/cases/{name}/{f}", f"{base}/{f}")
            continue
        if ext in OSPREY_LANGS:
            lines = [f"Origin: Nimblesite/osprey @ {OSPREY_COMMIT[:10]}, benchmarks/ (vendored by",
                     f"korulang/koru-benchmarks @ {KORU_COMMIT}, suites/osprey-compute-kernels/reference/cases/{name}/{f})",
                     "Licence: MIT (LICENSES/osprey-MIT)"]
        else:
            lines = [f"Origin: korulang/koru-benchmarks @ {KORU_COMMIT}, suites/osprey-compute-kernels/reference/cases/{name}/{f}",
                     "Licence: MIT (LICENSES/koru-benchmarks-MIT)"]
        put(f"{ok}/reference/cases/{name}/{f}", f"{base}/reference/{f}", lines + ["Copied unchanged apart from this header."])
origin_md(f"{OUT}/osprey", f"""
# Origin

The Osprey compute kernels. The reference implementations (`.osp`, `.rs`, `.c`, `.ml`,
`.hs`), `expected.txt` and `bench.json` come from the Osprey language's benchmark suite
(https://github.com/Nimblesite/osprey, `benchmarks/`, commit {OSPREY_COMMIT}, MIT,
copyright Christian Findlay), as vendored by https://github.com/korulang/koru-benchmarks
(`suites/osprey-compute-kernels/reference/cases/`, commit {KORU_COMMIT}). The `.c3`,
`.odin` and `.mojo` references and the Bend ports in `bend/` and `bend-par/` were
written by the koru-benchmarks authors (MIT). The Bend ports target bend 2.0.5; they
build unchanged with current bend2. The C references are built with `cc -O2` in their
own harness.
""")

# The Perceus set: Bend ports written for this work, references from Koka
pc = f"{SRC}/bench/perceus"
for name in sorted(os.listdir(pc)):
    if not os.path.isdir(f"{pc}/{name}"):
        continue
    kk = name.replace("-unsafe", "")
    put(f"{pc}/{name}/main.bend", f"{OUT}/perceus/{name}/main.bend", [
        f"Origin: nicolas-abril/bend @ {PERCEUS_COMMIT[:10]} (branch bench/perceus), bench/perceus/{name}/main.bend",
        f"A Bend port of koka-lang/koka @ {KOKA_COMMIT[:10]}, test/bench/koka/{kk}.kk,",
        "written for the bend2 optimisation work; deviations in perceus/README.md.",
        "Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it ports)."])
shutil.copy(f"{pc}/README.md", f"{OUT}/perceus/README.md")
kb = f"{SRC}/koka/test/bench"
for lang in sorted(os.listdir(kb)):
    if not os.path.isdir(f"{kb}/{lang}"):
        continue
    for f in sorted(os.listdir(f"{kb}/{lang}")):
        stem = f.rsplit(".", 1)[0].replace("rbtreeck", "rbtree-ck")
        if stem not in PERCEUS:
            continue
        put(f"{kb}/{lang}/{f}", f"{OUT}/perceus/reference/{lang}/{f}", [
            f"Origin: koka-lang/koka @ {KOKA_COMMIT[:10]}, test/bench/{lang}/{f}",
            "Licence: Apache-2.0 (LICENSES/koka-Apache-2.0), copyright Microsoft Research, Daan Leijen",
            "Copied unchanged apart from this header."])
origin_md(f"{OUT}/perceus", f"""
# Origin

The five programs of the Perceus paper ("Perceus: Garbage Free Reference Counting with
Reuse", PLDI 2021). `reference/<language>/` holds the implementations from
https://github.com/koka-lang/koka, `test/bench/`, commit {KOKA_COMMIT} (Apache-2.0,
copyright Microsoft Research, Daan Leijen): Koka, C++, OCaml, Haskell, Swift, Java and
Lean where they exist. The Bend ports (`<name>/main.bend`) were written for the bend2
optimisation work, on branch `bench/perceus` of https://github.com/nicolas-abril/bend
at {PERCEUS_COMMIT}; `README.md` lists every deviation from the Koka sources. The C++
`rbtree-ck` copies the whole map per checkpoint and is only usable at small sizes.
""")

# Respelled ports: the same algorithm written the way current Bend reads best
for f in ["r1", "r2", "r3"]:
    put(f"{SRC}/pgo/bench/pgo-queens/respell/{f}.bend", f"{OUT}/respelled/queens/{f}.bend", [
        f"Origin: nicolas-abril/bend @ {QUEENS_COMMIT[:10]} (branch bench/pgo-queens), bench/pgo-queens/respell/{f}.bend",
        f"A respelling of bendlang/bend @ {BEND_COMMIT[:10]}, bench/runtime/queens/main.bend:",
        {"r1": "the tagged Stats accumulator replaced by a (sols, nodes) pair.",
         "r2": "the C twin's state (cand, cols, ld, rd), bools passed by the caller, a fuel.",
         "r3": "r2 under @unsafe with no fuel."}[f],
        "Licence: Apache-2.0 (LICENSES/bend-Apache-2.0)."])
