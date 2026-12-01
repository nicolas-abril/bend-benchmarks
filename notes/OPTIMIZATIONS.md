# Compiler optimizations: bend3 vs bend2, and what to explore

Written 2026-11-12. bend2 is `bendlang/bend` (not `HigherOrderCO/Bend2`,
which is stale). bend3's last compiler commit is 2026-11-04; its benches
compare against bend2 v2.0.39.

Sources: the headers of `prep/*.bend` and `comp.bend`, `DESIGN-CHANGES.md`,
bend2's `comp.ts` log, and the open PRs on `bendlang/bend`. "Not found in
bend3" means a keyword search of `prep/`, `comp.bend` and `runt/`, not a
full read.

## 1. In bend3 today

- [x] Borrow inference (`prep/borrow.bend`): boxed parameters start
      borrowed, turn owned on escape; an escaping field is kept instead.
- [x] Inlining of small callees, only when it pays (`prep/inline.bend`,
      bend2's unfolds / `FOLD_FUEL`).
- [x] Constant folding of ops on literals, by mach's own rules.
- [x] Known-constructor / known-literal match takes its arm.
- [x] Loop unrolling on literals, up to 32 steps (`Inl.chain`).
- [x] Tail fusion: a tail call to a fun with one call site becomes its
      body (bend2's `emit_fuse`). Not deforestation.
- [x] Unboxed records (`prep/shape.bend`, `Wl`): non-recursive families
      of 2 to 8 words live in words, nested in place; loops carry them
      as words.
- [x] Node reuse (bend2's spares): a matched owned node is the spare a
      later build takes; a build stores only what changed.
- [x] Literal matches as word compares (`prep/lower.bend`, `mat_lits`).
- [x] Absurd last arm runs untested; self tail calls are loops; array
      cell offsets are u32 math.
- [x] `comp.bend`: Near / Far / Cold placement, `musttail` segments or a
      switch in a loop, u32-typed ops so clang vectorises.

Last measurement (README, 2026-11-03): runtime geomean 0.96 of bend2 on
M4 C one thread; slower in 16 of 32 x86 C cells (up to 1.27x).

## 2. Merged in bend2, not found in bend3

- [ ] #1792 (2026-10-26): hoist the node allocation every match arm
      makes; the stores become selects.
- [ ] #1814, #1950 (2026-10-29): a long loop over F32 math is a far call
      on the host (nbody 1.19x seq, 1.15x par).
- [ ] #2036 (2026-11-04): a wide def's boxed record stays boxed until a
      use needs it.
- [ ] #1806 (2026-10-21): a read-only walk borrows its list when a word
      shares a slot with a box.
- [ ] #1946, #1928: `blk_new` fills whole elements; clang vectorises the
      fill at a runtime depth.
- [ ] #2051 (2026-11-04): an unfold builds the callee's body once
      (compile time).

## 3. Open PRs in bend2 (none in bend3)

- [ ] #2031 deforestation: fuse a recursive consumer with the recursive
      producer it consumes, chains up to three deep. 3.7x seq, 4.5x par
      on its example. Draft. Over `comp.ts`'s 66,000-token cap.
- [ ] #2030 inline calls that pass a lambda to a non-recursive def,
      through matches on runtime values; no closure built. 1.6x to 2.7x.
      Draft. Over the cap. Supersedes #1866.
- [ ] #1810 constructor tails (tail modulo cons) and forks: build the
      constructor before the call that fills it. `List.map` in constant
      stack with no allocation. Draft.
- [ ] #1944 dense U32 matches as guarded C switches. 3.9x on its
      microbench. Draft.
- [ ] #2012 `Array.to_list` built directly from the flat block. About
      2.9x CPU time. Draft.
- [ ] #2019 matching `ANode` views the block instead of copying. Draft.
- [ ] #2114 shared-node takes inlined on the CPU. 10.7% fewer
      instructions. Draft.
- [ ] #2014 CUDA: a bang prefetches ring row 0's get and put words.

#2030 and #2031 share helpers (`lt_any`, `term_under`, `let_end`); the
second to merge rebases.

## 4. Ideas probed on bend2 (2026-11-12)

Method: for each idea, a "before" Bend program and a hand-optimised
twin, built with bend2 main (f3115277) on an M4, GPU off. This bounds
what the optimisation could gain before any compiler work. Probes and
the one experimental patch are in `/private/tmp/bend-opt/probes/`.

| # | Idea | Probe result | Verdict |
|---|---|---|---|
| 1 | Proof-backed rewrite rules | not probed: the gain is whatever rule fires; no demo or bench has a candidate | open |
| 2 | Specialise recursive higher-order defs | not applicable: a closure is affine and cannot be `+`, so such a def cannot be written; `~` templates already specialise | dead |
| 3 | Unboxed records in polymorphic nodes | `List<(U32 & U32)>` vs a hand-flattened list: 1.08x | not worth it |
| 4 | Array loop fusion | three index loops vs one: 1.93x (126 ms to 65 ms) | real, but no demo or bench writes pipelines, and fusing hand-written index loops is general loop fusion |
| 5 | Fork granularity | fork-per-call vs hand cutoff: 1.29x one thread, 1.19x all cores; the runtime already runs forks sequentially (`seq`), the cost is the jump to the join segment | implemented and rejected, below |
| 6 | Call-pattern specialisation | constructor state vs flat parameters: 1.00x (records are already words) | dead |
| 7 | Reuse across calls | tree insert frees the node before recursing and allocates in the continuation; open PR #1810 fixes it: 233 ms to 157 ms (1.49x) | covered by #1810 |
| 8 | Nat as a machine word | Nat loop vs U32 loop: Nat is not slower (684 ms vs 730 ms) | dead |

### The one implemented: a fork's sequential path runs its join inline

Patch: `fork-join-inline.patch` (+76 ttok in `emit_fork`; `comp.ts`
would be 66,038, 38 over the cap). Not opened as a PR.

- Fork microbench: 270 ms to 216 ms one thread (1.25x), 43 ms to 36 ms
  all cores (1.19x).
- Bench suite, one thread, instructions retired: tree-bitonic 144.3G
  to 172.0G (0.84x, wall 5.08 s to 6.35 s), tree-matmul 1.015x,
  tree-radix 1.049x; the other 14 within 1% on wall time (nbody 1.06x).
- Likely cause of the tree-bitonic loss (not confirmed): the join's
  body now has two copies, so an `INLINE` spin it calls
  (`spin_warp_zip`, `spin_stat_join`) has two call sites and clang
  stops inlining it.

### Where bend2 still loses to its C twins (one thread, GPU off)

hashmap 3.79x, lexer 1.92x, queens 1.47x, histogram 1.40x, symreg
1.36x, raytrace 1.26x, tree-radix 1.26x, merkle 1.22x, mandelbrot
1.19x, gameoflife 1.15x, bfs 1.11x; the rest at or under 1.03x.
hashmap (a shared chain read from an Array and walked) and lexer
(String as a cons list) say in their headers that the gap is by
design. These are better targets than the ideas above.

For bend3 specifically: every pass on Low adds to law 2's proof (M5,
"the front, pass by pass"). Source-level rewrites on checked terms
(#2030 / #2031) can instead be validated per use by core's conversion
check, so they need no new proof of the pass.

## 5. hashmap: where the 3.8x goes (2026-11-12)

Measured on bend2 main f3115277, one thread, GPU off, by editing the
emitted C by hand (files in `/private/tmp/bend-opt/hm/`: `main.c` is
the compiler's output, `look.c`, `ac.c`, `all.c` the edits). Cycles,
since the machine was loaded; all four print 1307803744.

| variant | instructions | cycles | vs base |
|---|---:|---:|---:|
| C twin | 3.22G | 2.57G | 3.78x |
| base (compiler output) | 18.50G | 9.71G | 1.00x |
| A: lookups read the bucket in place | 16.01G | 8.23G | 1.18x |
| A + C: the final sweep too | 12.13G | 6.99G | 1.39x |
| A + B + C: inserts too, chains never shared | 8.09G | 4.72G | 2.06x |

What the compiler does today, per bucket read: `Array.get` copies the
chain out (`blk_keep`: an atomic count add, and a count cell allocated
the first time), the walk (`has`) already borrows it, then the copy is
dropped (`term_sink`). Every chain node ends up behind a count cell,
so each step of a walk is two loads.

- A: `look` gets, `probe` lends the chain to `has` and drops it. The
  copy and the drop are the whole cost.
- C: `sweep` gets, `bmix` passes the chain to `len`, which owns and
  consumes it.
- B: `fill` gets, `ins` lends to `has`, `ins.put` conses onto the
  chain and sets the same slot. Needs the get and the set recognised
  as one take-and-put, three defs apart.

Why this is not a small change in `comp.ts`:
- The get, the use and the drop are in different defs (Bend needs a
  helper to destructure a computed value), and the compiler calls
  those helpers as C functions, so the analysis must be
  interprocedural.
- Borrowing is per parameter; here the parameter is the pair
  (array, element), and the array half is owned. It would need
  per-word borrows.
- An element read in place is only valid while its slot is not
  overwritten and the array not freed, so the callee must be known
  not to write the array before its last use of the element.
- `comp.ts` is at 65,962 of 66,000 ttok.

## 6. Borrowed container reads: two implementations compared (2026-11-12)

Both are uncommitted edits to `bend2/comp.ts` on bend2 main f3115277,
in worktrees `/private/tmp/bend-opt/gen` and `/private/tmp/bend-opt/arr`;
the diffs, tests and tools are in `/private/tmp/bend-opt/patches/`.

Shared core: `Array.get` of a boxed element reads the slot in place when
its consumer only lends the element. The pair `(array, element)` is a
"slot parameter": the array word is the callee's, the element is
borrowed, and any write, free or hand-on of the array while the element
is live makes the callee own it (the read then copies, as today).

- General (`gen`): the core, interprocedural through ownership facts,
  plus borrowed results: a def whose every result is a part of its
  borrowed parameter i answers a borrowed box, rooted where the caller's
  argument i is. Found by a probe pass before the fixpoint.
- Array-only (`arr`): the core, plus emission-level inlining of
  non-recursive flat helpers that take an array read, so the read, its
  uses and the write back share a scope; then `Array.set(a, i, v)` where
  v holds the value lent from `a[i]` moves it instead of copying, and
  the element family is no longer forced hot.

| | base | general | array-only |
|---|---:|---:|---:|
| hashmap, 1 thread | 2.393 s | 1.713 s (1.40x) | 1.162 s (2.06x) |
| hashmap, 8 threads | 410 ms | 302 ms (1.36x) | 208 ms (1.98x) |
| hashmap instructions | 18.50G | 12.13G | 8.12G |
| shared-tree lookup microbench (`g1.bend`) | 2.154 s | 0.257 s (8.4x) | 2.178 s (1.0x) |
| other 16 benches | - | C identical | C identical but histogram (same speed) |
| `comp.ts` ttok (cap 66,000) | 65,962 | 67,402 | 67,717 |
| diff | - | +130 / -15 | +152 / -16 |

hashmap's C twin: 0.58 s, so array-only leaves it 2.0x behind C.

Checks, both versions against base:
- local native lane (`run_tests.py`: build, run with the GPU off,
  compare with the `#|` lines): 881 tests pass on base, 0 differences.
- memory check (`mem.py`: frees poisoned with `-DBEND_POISON`, a count
  of live heap words at exit) on those 881 tests and 4 adversarial
  files: same output and same live count on every one.
- Not run: the cluster gates, the JS lane, Metal and CUDA.

Bugs the adversarial tests found on the way (fixed): an array dropped
before its element was read; the probe pass suppressing layout facts.
The existing tests caught neither of the first kind.

Limits: borrowed results cover a bare box result only (not a Maybe or a
pair), and only when the caller's argument is itself rooted (a borrowed
parameter or an array read); a tail call into such a def from another
def takes the result back. The take-and-put needs the same array word
and index variable in one scope after inlining.

## 7. The hybrid (2026-11-12)

Worktree `/private/tmp/bend-opt/hyb` (uncommitted, on bend2 main
f3115277); diff in
`/private/tmp/bend-opt/patches/hybrid-borrowed-results-and-array-places.patch`.
The array-only version plus the general version's borrowed results. Two
joins: an inlined def's result is no result of the unit (a scope flag),
and a def that answers a borrowed result is not inlined.

| | base | hybrid |
|---|---:|---:|
| hashmap, 1 thread | 2.411 s | 1.171 s (2.06x) |
| hashmap, 8 threads | 411 ms | 207 ms (1.98x) |
| hashmap instructions | 18.50G | 8.09G |
| shared-tree lookup microbench | 2.189 s | 0.259 s (8.5x) |
| histogram (C changes, inlining) | 1.573 s | 1.574 s |
| other 15 benches | - | C identical |
| `comp.ts` ttok (cap 66,000) | 65,962 | 68,402 |
| diff | - | +217 / -23 |

Checks against base: the local native lane (881 passing tests, 0
differences), the memory check on those 881 and on 5 adversarial files
(`a1`, `a2`, `g1`, `g2`, `h1`): same output and live count on all. Not
run: the cluster gates, the JS lane, Metal, CUDA. The `gen` and `arr`
worktrees are removed; their diffs are in the patches directory.
- PR #2135 (draft): https://github.com/bendlang/bend/pull/2135, branch opt/borrowed-reads on nicolas-abril/bend, worktree /private/tmp/bend-opt/hyb.

## 8. Profiling histogram, queens, symreg (2026-11-12)

bend2 main f3115277, one thread, GPU off, M4. Files in
`/private/tmp/bend-opt/pf/` and `/private/tmp/bend-opt/bn/`.

| bench | Bend instr / cycles | C twin instr / cycles | cycles ratio |
|---|---:|---:|---:|
| histogram | 44.36G / 6.37G | 27.95G / 4.59G | 1.39x |
| queens | 89.82G / 22.09G | 27.19G / 15.12G | 1.46x |
| symreg | 50.77G / 12.38G | 37.96G / 9.01G | 1.37x |

### Array index wrap (measured)

Every `a[i]` masks i to the array's size (`blk_at`). In the emitted
fill loop clang still vectorises the hash, but the masked index makes
the four stores scalar (and the loads likewise elsewhere). With the
mask removed by hand in the emitted C (same output on every bench):

| bench | base cycles | no mask | |
|---|---:|---:|---:|
| histogram | 6.36G | 4.96G | 1.28x (leaves it 1.08x behind C) |
| editdist | 10.63G | 8.33G | 1.28x |
| bfs | 15.89G | 14.29G | 1.11x |
| terrain | 8.83G | 8.71G | 1.01x |
| hashmap | 9.65G | 9.61G | 1.00x |

The other 12 benches index no array. This is an upper bound: wrapping
is the language's semantics, so the compiler may drop a mask only where
the index is in range (a proof, or a check hoisted out of the loop with
a masked fallback). Which loops carry the gain is not yet measured.

### queens and symreg (not isolated)

Both spend their time in one recursive def (`solve` 83% of samples,
`eval` 85%), the rest in its continuations. The recursion is not a tail
call, so each call writes a frame of up to 9 words to the heap stack and
each return is an indirect jump through the segment table, with a wide
register bank moved at every step; queens runs 3.3x the instructions of
its twin for 1.46x the cycles. No hand edit isolated a single cost, so
there is no measured bound here. A fix would be a design change (real C
calls for sequential non-tail recursion on the host).

## 9. Index bounds: mask-free loop copies (2026-11-12)

Draft PR #2137: https://github.com/bendlang/bend/pull/2137, branch
`opt/index-bounds` on nicolas-abril/bend, worktree
`/private/tmp/bend-opt/idx`, on bend2 main 9162bfe9. Independent of
#2135.

A spin is emitted twice when an access's index has a bound fixed for
the loop: an interval over the U32 and Nat operators, a Nat countdown,
a U32 counter and the conversions, emitted as C before the loop and
compared with the array's size. The copy without masks runs when every
check holds. Host only.

| bench | 1 thread | | 8 threads | |
|---|---:|---:|---:|---:|
| histogram | 1.572 s to 1.280 s | 1.23x | 350 ms to 289 ms | 1.21x |
| bfs | 3.937 s to 3.750 s | 1.05x | 620 ms to 568 ms | 1.09x |
| editdist | 2.636 s to 2.639 s | 1.00x | - | 1.00x |
| terrain | 2.186 s to 2.175 s | 1.00x | - | 1.01x |

Other 13 benches: identical C. Compile time +2%. `comp.ts` 69,018 ttok
(+3,056). Checks against main: 882 tests on the native and JS lanes, the
memory check on all 882, and `tests/run/array_index_bound.bend`.

Per-loop finding behind it: the hand-removed-mask bound (1.28x
histogram, 1.11x bfs) sits mostly in loops this covers; the rest is in
accesses inside helper defs. editdist's 1.28x bound was clang's
inlining moving, not the masks.

## 10. Index bounds through helper defs (2026-11-13)

Draft PR #2149: https://github.com/bendlang/bend/pull/2149, branch
`opt/index-bounds-helpers` on nicolas-abril/bend, worktree
`/private/tmp/bend-opt/idx2`, one commit (a38f56b0) on top of #2137's
b2086270. Stacks on #2137. Scratch files, tools and the hand-edit
variants are in `/private/tmp/bend-opt/idx2-work/`.

What it adds to #2137:
- The analysis and the mask-free copy emit a helper's body in place of
  the call (a flat def that takes an Array and does not call itself, at
  most 32 per loop), so its accesses get the loop's checks. The masked
  copy still calls the helper.
- Arrays in records and pairs are followed word by word. A helper's
  result counts as the array it was given only when every arm returns
  that array.
- Countdown floor: under an arm that took k successors off the
  countdown, the bound is `i0 + c * (n0 - k)`. #2137 used `i0 + n0`,
  one past the last index, so a loop over a whole array always ran the
  masked copy.
- An operator with an unbounded operand gives no bound. #2137 gave
  2^32 - 1 and duplicated the loop for a check that could never hold.
- The size class comes from the masked copy alone, as on main. #2137
  measured both copies, which could turn an F32 loop main inlines into
  a far call. This changes #2137's behaviour.

Against #2137, one thread, GPU off, M4 (machine loaded, load average 20
to 30; the instruction counts repeat to 0.1%, the cycles do not):

| bench | instructions | | cycles | |
|---|---:|---:|---:|---:|
| editdist | 49.77G to 36.89G | 1.35x | 13.13G to 8.69G | 1.51x (1.28x in the quietest run) |
| histogram | 32.96G to 30.81G | 1.07x | 6.09G to 5.87G | 1.04x |
| terrain | 43.86G to 41.16G | 1.07x | 10.10G to 9.88G | 1.02x |
| hashmap | 18.50G to 18.45G | 1.00x | 9.21G to 9.22G | 1.00x |
| bfs | 23.95G to 23.96G | 1.00x | 15.28G to 15.29G | 1.00x |

Other 12 benches: identical C. Microbench (`mb/m1.bend`: fill a whole
2^16-cell `Array<U32>`, then two in-place updates through a helper):
28.22G instructions on main and on #2137, 4.03G on #2149 (7.0x; cycles
5.08G to 0.95G). `comp.ts` 70,103 ttok (#2137 69,018, main 65,962).
Emitted C grows 20% for terrain, 5% or less elsewhere. Wall time not
measured.

Checks against #2137: the native lane (884 tests, no status differs);
JS identical on all 884 and C identical on 873; for the 11 that differ,
a build whose mask-free accesses abort when out of range runs clean and
the memory check matches; the five changed benches run clean in that
range-checked build at full size and print their results with Metal
on; a new test `tests/run/array_index_helper.bend`. Not run: the
cluster gates, CUDA.

Section 9's "clang's inlining moving" for editdist is wrong; section 12
has what it was.

Bug found and fixed (commit 6354a016 on the branch, 2026-11-13): a Nat
parameter fixed for the loop, matched `1n+p`, with the index
`x - from_nat(p)`, got the bound of `m` for `m - 1`, so the mask-free
copy wrote one cell past the array (7 on main and #2137, 0 on
a38f56b0). `ix_word` now applies the successors taken to the bounds of
any role. Looking for siblings found three more unsound bounds, two of
them in #2137 itself, which printed 0 where main prints 7 on both
(reproduced; ported to `opt/index-bounds` on 2026-11-14 as debfcdc6,
with five cases added to `tests/run/array_index_bound.bend`; #2137 is
now 69,093 ttok, and `opt/index-bounds-helpers` has that commit merged
in as 7e809d17):
- A countdown past 2^32 under a second countdown: the bound saturates
  to 2^32 - 1, meaning none, and taking a successor off made it a bound
  again. Reproducer `idx2-work/bug/big_nat.bend`.
- An operator known by name alone: a file's own `def U32.is_far` used
  as an index got the bound [0, 1]. An operator is now Base's def of
  that name. Reproducer `idx2-work/bug/own_is.bend`.
- The countdown floor above had the same saturation mistake.

The fix changes no instruction count. `comp.ts` is now 70,235 ttok.
New test `tests/run/array_index_carry.bend` (29 lines; #2137 prints 2
wrong). A fuzzer (`idx2-work/tools/fuzz.py`: random loops, index
expressions and entry values) gives main's output on 954 files with
the range-checked build never firing; it catches the first bug on the
old commit (2 of 147) but neither of #2137's (0 of 147). Native lane:
885 pass. Not rerun after the fix: Metal, 8 threads, `repo.ts`.

Left: bfs's indexes come out of the queue array, so intervals cannot
bound them (about 6% of its cycles by hand edit); an index that goes
through a def call (terrain's `b2u`) gets the whole range; a counter
kept in a record that a helper steps has no bound.

## 11. hashmap: what is left after #2135 (2026-11-13)

Draft PR #2151: https://github.com/bendlang/bend/pull/2151, branch
`opt/hashmap-rest` on nicolas-abril/bend, worktree
`/private/tmp/bend-opt/hm2` (commit 0cd7df26, on bend2 main 011b54d3).
Independent of #2135 and #2134. Scratch files in
`/private/tmp/bend-opt/hm2-work/`.

Per phase, #2135's compiler against the C twin, one thread, GPU off
(instructions / cycles, minimum of 12 interleaved rounds):

| phase | C twin | #2135 | gap |
|---|---:|---:|---:|
| fill | 1.32G / 0.23G | 1.66G / 0.59G | +0.34G / +0.36G |
| look | 1.60G / 1.94G | 1.97G / 2.43G | +0.37G / +0.49G |
| sweep | 0.32G / 0.34G | 0.37G / 0.37G | +0.05G / +0.03G |
| drop of the table | none | 4.12G / 1.20G | +4.12G / +1.20G |
| total | 3.22G / 2.56G | 8.09G / 4.54G | |

Half of the instructions are the final drop of the table, which the
twin does not do. No count cells are left in the loops, the hash is the
twin's instruction sequence, and nothing in the hot path is a segment
call.

Bounds by hand edit of #2135's emitted C (same output):

| cause | instructions | cycles | |
|---|---:|---:|---|
| generic `term_drop` walk vs a loop typed by the element | -3.49G | -0.71G | the implementation's; #2151 gets about half |
| what a typed drop still costs (the twin resets a pool) | 0.63G | 0.49G | by design |
| alloc pops an intrusive free list (vs a side stack of addresses) | -0.37G | -0.31G | allocator design; the L1-miss reading is inferred |
| node size: the twin with 16-byte nodes and 8-byte heads | 0 | twin +0.47G | by design (64-bit terms) |
| shared-cell test in the walks (`term_peek`) | -0.23G | -0.08G | under 5% |
| `has` carries its flag and stops one node late | -0.17G | -0.02G | the bench's spelling |
| index mask | -0.01G | noise | nothing |

About 1.0G of the 2.0G cycle gap is by design (node size, node-by-node
freeing, the carried flag).

#2151: in `term_drop`, a constructor node whose fields are all trivial
but the last is freed at once and the walk goes on with the last field.
A run-time test, so it covers any list of words. +12 lines in the C
runtime, a new test `tests/rfc/drop_list.bend`; `comp.ts` 66,105 ttok
(+143, 105 over the cap).

| | before | after | |
|---|---:|---:|---:|
| hashmap on main, instructions | 18.50G | 16.72G | -9.6% |
| hashmap on main, cycles (medians, loaded) | 11.27G | 10.80G | -4% |
| hashmap on #2135, instructions | 8.09G | 6.22G | -23% |
| hashmap on #2135, cycles | 4.60G | 4.18G | -9% |
| build and drop a 1M-node list of words, 200 times | 26.46G / 5.62G | 13.64G / 2.85G | -48% / -49% |
| `List<U32>` 1M + `String` 1M built and dropped, 100 times | 37.46G / 7.38G | 24.65G / 5.09G | -34% / -31% |

Suite, instructions: hashmap -9.68%, tree-radix -0.39%, merkle +0.13%
(worst), the other 14 within 0.05%. Cycles were too noisy to use (the
machine was loaded). Checks against main: the native lane (882 tests),
the memory check on those, the new test and the 5 adversarial files;
the new test fails five deliberately wrong versions of the path. Not
run: the cluster gates, CUDA, Linux, `tsc`.

#2134 (`ai/shared-borrow`) on hashmap: 18.59G to 15.78G instructions
on main (the gain is in sweep), nothing on top of #2135, which already
leaves the chains unshared. The two conflict in `emit_args`; a
resolution that builds is in `hm2-work/merge-2134-onto-2135.patch`
(only hashmap was run on it). #2070 (the allocator PR) does not change
hashmap on main.

Not implemented: a drop typed by the element (drop 2.24G to 0.63G
instructions, about 5% of cycles on #2135 + #2151; needs drop code per
type); a non-intrusive free list (about 5% of cycles in fill; an
allocator redesign on host and device).

## 12. editdist: what the 1.28x was (2026-11-13)

No PR. Files in `/private/tmp/bend-opt/edi-work/`. One thread, GPU off,
M4; instructions / cycles from `/usr/bin/time -l`.

Not inlining: the inline remarks of main's output and of the
hand-unmasked C differ by one line, the call the edit deletes. Two
separate effects:

- Instructions: GVN load PRE in `spin_row` (after `cell` and
  `cell.f1` to `cell.f4` inline into it). Masked, clang reloads
  `cur[j]` from memory each cell (23 instructions); unmasked, it
  carries the value in a register (17). Why the mask blocks PRE is
  inferred from LLVM's source (address translation through the back
  edge does not handle `and`), not traced.
- Cycles on a P-core: code placement. In main's binary the min chain's
  last `cmp` / `csel` pair straddles a 64-byte boundary. One `nop`
  executed outside the loop gives the same speed as removing the masks.
  The cause (broken `cmp` + `csel` fusion) is inferred; no PMU counters.
- Cycles on an E-core: the reload costs 2.1x at any placement. This is
  the gain #2149 collects.

| variant | instr / cell | instructions | P-core cycles | E-core cycles |
|---|---:|---:|---:|---:|
| main's output | 23 | 49.78G | 10.62G | 19.91G |
| same C plus one `nop` outside the loop | 23 | 49.78G | 8.49G | 19.86G |
| all masks off by hand | 17 | 36.81G | 8.33G | 9.36G |
| `cur` read and write unmasked only | 19 | 41.18G | 8.83G | 9.72G |
| #2149 | 17 | 36.89G | 8.58G (loaded) | 9.32G |
| C twin | 18 | 38.90G | 8.47G | 9.28G |

E-core numbers are one run each (`taskpolicy -b`). Shifting each loop
in 4-byte steps, one placement in 16 costs about 25% on a P-core, in
every shape. Consequence for measuring: any change to the emitted C
moves the loop, so a cycle difference on an editdist-like loop needs a
placement sweep or instruction counts before it is believed. The rest
of the suite was not swept (only bfs: flat).

Unmasking some sites and not others can be much slower on a P-core:
the `cur[j]` read alone 22.36G cycles, `prev[j+1]` alone 17.09G. Cause
not identified.

After #2149 editdist has no gap to its twin (17 instructions a cell
against 18, both about 4 cycles a cell). Both are bounded by the
loop-carried min chain: `min(min(up+1, diag+cost), left+1)` instead of
`min(min(up+1, left+1), diag+cost)` takes the recurrence from 4 cycles
to 3 (6.52G cycles, 1.32x on a P-core, 1.13x on an E-core), the same in
Bend and C. `umin` is a user def, so this is an edit to the bench and
its twins, not a compiler change.

Rejected: an inline attribute or smaller helpers (inlining is already
complete); forwarding the last stored cell with the masks kept (P-core
8.53G, E-core 11.71G, 54G instructions). `-falign-loops` gave no clean
reading under load. x86 unmeasured.

## 13. gameoflife, merkle, tree-radix profiled (2026-11-13)

bend2 main 011b54d3, one thread, GPU off, M4, instructions / cycles,
least cycles of interleaved runs on a loaded machine (cycles move about
10% between batches). Files in `/private/tmp/bend-opt/tre-work/`.

| bench | Bend | C twin | cycles ratio |
|---|---:|---:|---:|
| tree-radix | 13.81G / 15.13G | 8.29G / 12.21G | 1.24x |
| merkle | 47.32G / 18.54G | 49.84G / 14.94G | 1.24x |
| gameoflife | 172.35G / 31.81G | 158.61G / 27.70G | 1.15x |

### gameoflife: draft PR #2152

https://github.com/bendlang/bend/pull/2152, branch `opt/hot-loop-calls`
on nicolas-abril/bend, worktree `/private/tmp/bend-opt/tre` (commit
408e7171). `spin_step` is the one spin clang leaves out of line; `run`
calls it 32 times per soup. The twin marks `board_step` `always_inline`
by hand.

`emit_spin` prefixes a call with `HOT` (`[[clang::always_inline]]` on
the host under clang 17+, empty on the device) when the caller is in a
tail-call loop and the callee is flat, does not loop, has more than one
call site and is over `HOT_SIZE` = 1024 terms counting its flat
callees.

gameoflife: 172.35G / 31.81G to 145.63G / 27.85G (1.14x cycles, 1.18x
instructions; twin 27.70G cycles). 8 threads 2.60 s to 2.21 s. Other 16
benches: byte-identical object code. `comp.ts` 162 ttok over the cap.

The size floor is there because marking every loop call was worse:
forced inlining runs before clang's inliner and changes its choices
(bfs 28.8G to 40.4G instructions, gameoflife 1.25x the cycles on 0.75x
the instructions). `HOT_SIZE` rests on one data point: every other
multi-site loop callee in the suite is at most 544 terms and already
inlined; `step` is 13,630. Among the demos only `app_slash_boss_3d`
has marked sites (18; build time unchanged, `__TEXT` +0.45%).

Checks against main: emitted C equal to main's without the `HOT` lines
and JS identical on the 882 passing tests; the native lane; the memory
check; a new test `tests/run/loop_call_inline.bend`; gameoflife on
Metal. Not run: the cluster gates, CUDA, clang 14 to 16. Not covered:
non-tail recursive callers, calls two defs below a loop.

### merkle: not compiler overhead

All of it is `blk`'s loop (252M blocks at 188 instructions), the same
LLVM IR as the twin's. The gap is the twin's
`#pragma clang loop unroll_count(6)`: without it the twin runs 46.89G /
18.48G, Bend's speed. The pragma does nothing on the `for (;;)` shape
the compiler emits, and on a `while` it gains only with a u32 counter
(Nat is u64) and a count of 5 or 6, where clang's backend happens to
interleave the unrolled blocks (50.34G / 15.01G). Not something to
emit. #1810, #2114, #2134 and #1944 leave merkle unchanged.

### tree-radix: mostly #1810

#1810 against its own base: 13.78G / 15.20G to 11.77G / 12.58G (1.21x),
leaving about 1.03x to C. `chk` not freeing (hand edit) and merge arms
returning the unchanged node (hand edit): no gain. #2114, #2134, #1944:
none. Peak RSS 682M against the twin's 256M (16-byte nodes against
8-byte pairs). What is left after #1810 was not isolated.

## 14. queens and symreg: real C calls bounded and rejected (2026-11-13)

Hand edits of the emitted C, bend2 main 011b54d3, one thread, GPU off,
M4, minimum cycles over interleaved runs on a loaded machine (ratios
under 2% are noise). Files in `/private/tmp/bend-opt/ccall-work/`.

| queens (`solve`) | instructions | cycles | vs base |
|---|---:|---:|---:|
| C twin | 27.19G | 15.11G | 1.46x |
| base | 89.83G | 22.06G | 1.00x |
| return through a compare chain, not the table jump | 88.65G | 21.08G | 1.05x |
| the two identical continuations merged | 89.83G | 19.93G | 1.11x |
| C function, result through the spin out-pointer | 86.16G | 20.38G | 1.08x |
| C function, result as a struct in registers | 80.79G | 19.29G | 1.14x |
| same, in a shape a compiler could emit (wrapper, stack check) | 80.81G | 19.39G | 1.14x |
| C function, `preserve_none`, struct result | 75.68G | 19.13G | 1.15x |

| symreg (`eval`) | instructions | cycles | vs base |
|---|---:|---:|---:|
| C twin | 37.96G | 9.01G | 1.37x |
| base | 50.77G | 12.38G | 1.00x |
| return through a compare chain | 57.06G | 16.44G | 0.75x |
| C function, out-pointer | 77.33G | 12.25G | 1.01x |
| C function, value in a register | 55.05G | 10.87G | 1.14x |
| wrapper shape, with stack check | 59.45G | 11.87G | 1.04x |
| C function, `preserve_none` | 50.40G | 11.50G | 1.08x |

What the costs are:
- Frame writes to the heap stack: no gain of their own (C calls with
  the out-pointer convention give 1.08x and 1.01x).
- The result convention is what makes C calls pay (register results,
  1.14x), not the calls.
- queens' separable cost was the return's target: `solve`'s two
  descending arms pushed two textually identical continuations, so the
  indirect return had two targets chosen a subtree earlier. One target
  gives 1.11x with no instruction change.
- Register bank moves: not isolated; the whole instruction difference
  between segments and C is -10% on queens and +8% on symreg.

Real C calls rejected: over the merged continuation they add 1.03x to
1.04x on queens, and 0.97x to 1.14x on symreg depending on clang's
shape; the fastest symreg variant runs 8% more instructions (8
callee-saved registers saved on every call). They also need a fallback
for deep recursion (pool threads have a 512 KB C stack, the heap stack
is 2 GiB a thread, and the main thread cannot move because AppKit
needs it). Not prototyped in `comp.ts`.

Inferred, not measured (and refuted in section 18: symreg's cycles
follow taken branches, not mispredictions, and results already travel
in registers): symreg's cycles are set by how well the
predictor learns the tag dispatch over each tree; the rest of queens'
gap (3.3x instructions) is the Bend source's shape (16 parameters, a
fuel, `ret` as a tagged accumulator).

### Draft PR #2153: equal continuations are emitted once

https://github.com/bendlang/bend/pull/2153, branch `opt/c-calls` on
nicolas-abril/bend (the name is from the brief; it is not the C-calls
design), worktree `/private/tmp/bend-opt/ccall` (commit 755478e7).
`segs_fuse` in `compile_book`: continuation segments whose text is
equal after renaming locals by first appearance are emitted once, to a
fixpoint. Entries, closures and joins are not fused. +23 / -1 in
`comp.ts`; 66,251 ttok (251 over the cap).

| bench | threads | instructions | cycles (min) | |
|---|---:|---:|---:|---:|
| queens | 1 | 89.83G to 89.83G | 22.06G to 19.93G | 1.11x |
| queens | 8 | 89.88G to 89.88G | 24.84G to 22.57G | 1.10x |
| symreg | 1 | 50.78G to 50.76G | 12.46G to 12.28G | 1.01x (noise) |

queens wall, one thread: 5.55 s to 5.01 s; its gap to the twin goes
from 1.46x to 1.32x. Other 15 benches: identical C. Segments:
`pure_hvm5_mini` 645 to 608, `app_slash_boss_3d` 778 to 756.

The gain is in cycles only, at an unchanged instruction count, so it
was checked against placement (section 12): 16 positions in 4-byte
steps, 6 interleaved rounds, minimum per position.

| build | min | median | max |
|---|---:|---:|---:|
| base | 21.93G | 22.14G | 22.41G |
| fused | 19.89G | 20.00G | 20.39G |

No overlap; per position the ratio is 1.093x to 1.111x. Placement alone
moves either build by about 2%. PMU counts (`xctrace`, scaled to the
full run): mispredicted branches 577M to 508M, of them indirect 78.4M
to 0.07M, which confirms the mechanism.

Checks against main: 780 tests emit identical C; the 125 that differ
were run (no differences) and pass the memory check; Metal on the 3 of
those with `!` calls; a new test `tests/run/fused_continuations.bend`.
Not run: the cluster gates, CUDA, `tsc`, the full JS lane.

## 15. raytrace and mandelbrot profiled (2026-11-13)

bend2 main 011b54d3, one thread, GPU off, M4, instructions / cycles,
best of 3 to 9 interleaved runs (cycles drift about 5% between
sessions; compare within a table). Files in
`/private/tmp/bend-opt/flt-work/`. Neither gap is the compiler's: the
twins are not like for like.

### raytrace: the gap is FMA

| variant | instructions | cycles | output |
|---|---:|---:|---|
| Bend | 82.96G | 19.18G | 1924309504 |
| C twin, plain `-O3` (clang fuses `a*b+c`) | 67.42G | 15.46G | 1924309520 (differs) |
| C twin, `-ffp-contract=off` | 79.95G | 19.64G | 1924309504 |
| Bend C with `fp contract(fast)` by hand | 75.83G | 15.78G | 1924310122 (differs) |
| Bend C, `spin_trace` INLINE instead of FAR | 79.81G | 18.99G | same |

Bend's F32 is uncontracted by definition, so there is nothing to
remove. Against a twin that prints the same number Bend is level. The
fork tree is about 3% (4.02G instructions / 0.62G cycles against the
twin's two loops), the FAR `spin_trace` from #1814 1%, SLP 0%.

### mandelbrot: the gap is `asr8`

| variant | instructions | cycles |
|---|---:|---:|
| Bend | 43.45G | 19.76G |
| C twin | 34.59G | 16.60G |
| `asr8` as a native arithmetic shift, by hand in the C | 34.89G | 16.94G |
| `asr8` respelled in the Bend source | 34.89G | 16.90G |
| pass 1 run 8 pixels at a time, by hand in the C | 39.96G | 12.37G |
| #2154 | 28.34G | 11.50G |
| #2154 plus the respelling | 23.01G | 10.46G |

Bend has no signed shift, so the bench writes
`(v >> 8) | (v >> 31 ? 0xFF000000 : 0)`, which Apple clang 17, clang 22
and gcc 16 do not fold; the twin writes `(int32_t)v >> 8`. With that
fixed Bend is 1.02x from the twin. A spelling that does fold:
`U32.sub(U32.shrn(U32.xor(v, 2147483648), 8n), 8388608)`. Not changed
in the bench; a signed-shift primitive would be the clean fix.

### Draft PR #2154: a countdown loop's inner loops run 16 at a time

https://github.com/bendlang/bend/pull/2154, branch
`opt/countdown-lanes` on nicolas-abril/bend, worktree
`/private/tmp/bend-opt/flt` (commit 177637a1). Host only. A flat
countdown loop that calls a second countdown loop over words each turn
runs the next 16 turns' calls together: each lane takes the inner
loop's starting arguments, the inner body steps all lanes a round at a
time (clang vectorises it), and each turn reads its result instead of
calling. A count clang can see at compile time, or one under 8, leaves
the loop as main emits it.

| bench | main | #2154 | | C twin |
|---|---:|---:|---:|---:|
| mandelbrot | 43.45G / 19.76G | 28.34G / 11.50G | 1.72x | 34.59G / 16.60G |
| gameoflife | 172.35G / 31.81G | 172.39G / 22.18G | 1.43x | 158.61G / 27.70G |

Wall, best of 5, noisy: mandelbrot 4.97 s to 2.92 s (1 thread), 1.35 s
to 0.82 s (8); gameoflife 8.07 s to 5.57 s, 2.42 s to 1.93 s.
gameoflife's gain is at an unchanged instruction count (16 independent
boards in flight; inferred). Other 15 benches: identical C. Of the 941
programs that build under `bench/runtime`, `demos` and `tests`, 938
emit identical C. Runtime-count crossover on a hash microbench: level
at 2 and 4, 1.6x at 8, 2.3x at 16, 3.2x at 32. `comp.ts` 68,071 ttok
(+2,109).

Checks against main: the native lane (882 tests), the JS lane, a new
test `tests/run/countdown_lanes.bend`, both benches on Metal. Not run:
the cluster gates, CUDA, Linux and x86, `tsc`, the memory check on the
two full benches.

Open points: the next 15 turns' calls run before the rest of the
current turn, so a program that already dies can die at a different
point. Reach today is two benches and no demo. Not covered: an
argument bound by an earlier `let`, a loop inside a forking def, a
literal long count, mandelbrot's second pass. Not measured together
with #2152, which also changes gameoflife.

## 16. lexer profiled (2026-11-14)

bend2 main f0cf0a7c, one thread, GPU off, M4, quiet machine. Files in
`/private/tmp/bend-opt/lex-work/`.

| | instructions | cycles | wall |
|---|---:|---:|---:|
| Bend | 53.41G | 8.40G | 2.07 s |
| C twin | 17.76G | 4.28G | 1.01 s |
| ratio | 3.01x | 1.96x | |

Per line (8,388,608 lines of about 60 characters), instructions /
cycles, from builds that generate 64 lines and then lex them:

| phase | C twin | Bend main | after #2162 | after #2161 |
|---|---:|---:|---:|---:|
| generate the line | 1,087 / 248 | 3,449 / 596 | 1,825 / 379 | 3,449 / 584 |
| lex it (walk and free each node) | 988 / 304 | 3,012 / 522 | 3,012 / 522 | 2,710 / 518 |
| fork tree, alone | 3.5 / 1 | 53 / 11 | same | same |

There is no separate drop: `lex` frees each node as it walks.

What is by design, from C twins written for this (cycles per line):

| C twin variant | generate | lex |
|---|---:|---:|
| bytes (the suite's twin) | 248 | 304 |
| cons list of 16-byte nodes, raw pointers, freed node by node | 286 | 254 |
| same list, Bend's reference encoding (tag, aux, index into a u64 heap) | 306 to 341 | 491 |
| same, lexer spelled as Bend's three-mode machine | 341 | 534 |
| Bend main | 596 | 522 |

The header's "a cons list where C walks bytes" is not the gap: C over a
cons list of raw pointers is level with C over bytes (540 against 552).
Lexing is by design at Bend's reference encoding (522 against 534): the
cost is decoding a reference on the pointer chase, about 4 cycles a
character (mechanism inferred). Generation was the implementation's
(596 against about 341): `gen`'s non-tail recursion over a template
that is a literal.

Open drafts on lexer: #2148, #1944, #2153, #2152, #2134 and #2151
change nothing; #1810 gives -2.4% instructions and no cycles.

Hand-edit bounds (base 53.41G / 8.40G):

| cause | instructions | cycles | |
|---|---:|---:|---|
| `gen`'s recursion over the literal template, source unfolded by hand | 39.05G | 6.60G | #2162 |
| `ident` / `num` non-tail recursion as forward loops | 49.34G | 8.36G | #1810's ground |
| allocator count and hand-off test removed | 47.50G | 7.83G | free side: #2161 |
| mode machine as three loops, like the twin | 44.14G | 9.18G | rejected: slower |
| reference decode as a byte offset in `ctr_take` | 54.91G | 8.29G | by design; not emitted |
| fork tree | 0.45G | 0.09G | by design |

Every edit together: 26.27G / 6.56G.

### Draft PR #2162: a statement's call unfolds into a def that is not flat

https://github.com/bendlang/bend/pull/2162, branch
`opt/unfold-statements` on nicolas-abril/bend, worktree
`/private/tmp/bend-opt/lex-work/unf` (commit e8ac088c). `emit_unfold`
only unfolded into flat defs; now a tail call or a let-bound call with
a constant argument unfolds into any def. Refused: a residue that forks
or bangs, and one that keeps a call leading back to the unfolded def.
`comp.ts` 67,137 ttok.

| | main | #2162 |
|---|---:|---:|
| lexer instructions | 53.407G | 39.784G (-25.5%) |
| lexer cycles, 16-placement sweep (least / median / most) | 8.383G / 8.442G / 8.765G | 6.464G / 6.508G / 6.577G |
| lexer wall, 8 threads | 0.39 s | 0.30 s |
| symreg instructions | 50.767G | 50.364G (-0.8%) |

Other 15 benches: identical C. lexer goes from 1.96x to 1.52x of its
twin. Costs: compile time +6% over 902 programs and +45% on
`app_slash_boss_3d` (its C +5.1%); `base/list_sort` emits 2.16x the C.
Checks: the native lane (883, no status differs); the 464 programs
whose C changes give the same output and live count under
`-DBEND_POISON` and the same output at 8 threads; two new tests.
Two bugs found by the checks and fixed (a bare reference to a folded
op; a forking def unfolded into a `!` def, which overflowed on Metal).
Not run: the cluster gates, CUDA, Linux and x86, `tsc`.

### Draft PR #2161: a free tests the sign of its lane's count

https://github.com/bendlang/bend/pull/2161, branch `opt/free-count` on
nicolas-abril/bend, worktree `/private/tmp/bend-opt/lex` (commit
b2a08670). A free goes from 12 instructions to 8; the allocator's
behaviour is unchanged (a hash of every alloc, free, hand-off and miss
equals main's on 885 of 900 programs, the rest IO tests that vary on
main). `comp.ts` 66,074 ttok.

| bench | instructions | cycles, sweep median |
|---|---:|---:|
| tree-bitonic | -8.12% | +1.2% |
| tree-radix | -6.17% | -1.2% |
| lexer | -4.75% | -2.5% |
| kmeans | -2.35% | 0 |
| hashmap | -1.67% | 0 |
| tree-matmul | -1.55% | +0.9% |

Other 11 within 0.07%. The gain in time is lexer's alone;
tree-bitonic's loss follows code offsets inside the function (two
`nop`s after the count's store bring it back to main's speed; one or
three do not). To be judged on cycles before merging.

Both together on lexer: 37.25G / 6.43G, 1.50x of the twin. Left: the
lexing phase (by design) and, in generation, the `ident` / `num` frames
and the alloc-side count.

## 17. The koru osprey kernels on current Bend (2026-11-15)

`~/Software/koru-benchmarks/suites/osprey-compute-kernels/` has 22 small
kernels with C references and Bend ports (`bend/`, and 17 forked in
`bend-par/`). Its recorded board is bend 2.0.5 on an M2 Pro. Rebuilt
here with bend main f0cf0a7c (2.0.40) on an M4, Apple clang 17; all 22
ports and all 17 forked ones build unchanged and match their oracles.
Files in `/private/tmp/bend-opt/koru-work/`.

Start-up is not a cause: a Bend program that prints a constant takes
0.96 to 1.10 ms against C's 0.80 to 0.91 ms (12.17M instructions
against 9.80M); the thread pool opens at the first fork (+0.16 ms).

Net of start-up, one thread, cycles against the C reference at `-O2`
(Bend ahead or level on 9, more than 1.2x behind on 12; the old board
had it behind on 19):

| kernel | C cycles | Bend cycles | net ratio | cause |
|---|---:|---:|---:|---|
| powmod | 90.3M | 5024.6M | 57.6x | A (the port) |
| factorial | 134.6M | 2119.9M | 16.1x | A (the port) |
| textstats | 6.7M | 31.3M | 7.82x | H |
| pascal | 103.3M | 459.0M | 4.55x | F (the port), G |
| digitsum | 19.0M | 62.4M | 3.70x | B, E |
| collatz | 37.1M | 97.0M | 2.75x | B, E |
| isqrt | 38.1M | 83.7M | 2.29x | B, D, F |
| exprtree | 15.9M | 29.6M | 2.03x | A |
| fib | 66.7M | 102.0M | 1.55x | G, D |
| primes | 23.2M | 34.1M | 1.52x | C |
| tak | 123.8M | 173.9M | 1.41x | G |
| hanoi | 133.4M | 184.0M | 1.38x | D, G |
| coprime, gcdsum, listops, josephus | | | 1.00x to 1.09x | |
| wordfreq, nestedloop, coins, binarytrees, ackermann, mutual | | | 0.17x to 0.88x | |

Causes:
- A. `Nat` stops at 2^48 - 1 and there is no 64-bit integer (still
  true), so the ports emulate a product with a 20 to 30 step doubling
  loop. That loop is the port's choice: two limbs keep every
  intermediate under 2^48 (powmod 5025M to 247M cycles, 2.7x of C;
  factorial 2120M to 214M, 1.6x; exprtree 29.6M to 13.0M, 0.8x). A wide
  product or a mulmod primitive would be the clean fix.
- B. `Nat.div` / `Nat.mod` were `Pair.fst` / `Pair.snd` of the native
  `Nat.divmod`, and the generic `Pair` defs test whether the unused
  half is a heap pointer. Fixed in #2173.
- C. `Nat.mul` tested overflow with a 64-bit division on every call.
  Fixed in #2174.
- D. The 2^48 test after every add and mul. By design. Bound on top of
  B: isqrt -32% cycles, hanoi -16%, digitsum -5% (one build each, not
  swept). It also stops clang turning a recursion into a loop.
- E. Linear recursion under `Nat.add`, which C compiles to a loop.
  Fixed in #2175.
- F. The port's spelling. pascal recurses past `k == n` down to
  `n == 0`: a C twin with that recursion costs 402M cycles against the
  reference's 105M; spelled as the reference Bend is at 137.6M (1.33x).
  Underneath: the natural spelling of a computed test is a helper def
  that matches the value and tail-calls back, and a tail-call cycle
  across defs is never flat, so the loop becomes a segment. Base's
  `String.starts_with.go` and `String.contains` have that shape. Not
  implemented or bounded: a single-entry tail cycle made flat.
- G. Non-tail call and return (measured only; section 18's ground),
  from C twins with Bend's Nat rules and plain C calls: all of tak's
  gap, about half of fib's, about 14% of hanoi's, about 20% of
  pascal's.
- H. Base's String functions. `String.contains` is 75% of textstats'
  instructions: it owns both arguments, so each position bumps counts,
  rebuilds a node and calls `starts_with` as a segment. A twin with
  flat helpers over the same cons lists runs 38.0M instructions against
  205.4M. Needs F's flat cycles plus borrowing; #2148, #2134, #1810,
  #2153, #2152 and #1944 change nothing there.

Stale in the suite's README: "no mutual recursion" (under `@unsafe` a
def may call one below it); "no stdin" probably (inferred from Base's
`File.read_line`, not run). Still true: `@unsafe` for 8 kernels, the
48-bit `Nat`, no `if`.

### Draft PRs (one thread, instructions / cycles)

- #2173 https://github.com/bendlang/bend/pull/2173, `opt/nat-divmod`:
  `Nat.div` / `Nat.mod` are one native division each. `comp.ts` 65,997
  ttok (under the cap).
- #2174 https://github.com/bendlang/bend/pull/2174, `opt/nat-mul`:
  `Nat.mul` divides for its overflow test only when an operand reaches
  2^32. 65,980 ttok (under the cap).
- #2175 https://github.com/bendlang/bend/pull/2175,
  `opt/nat-accumulate`: a def whose tail is `Nat.add` of one self call
  (or `1n+f(..)`) runs as a loop. 66,444 ttok.

| kernel | main | #2173 + #2174 | vs C, net cycles |
|---|---:|---:|---:|
| isqrt | 304.8M / 83.7M | 164.5M / 58.2M | 2.29x to 1.56x |
| primes | 112.9M / 34.1M | 84.5M / 23.0M | 1.52x to 0.96x |
| powmod | 6901.7M / 5024.6M | 4728.1M / 3587.0M | the port |
| coprime | 338.9M / 265.8M | 183.5M / 253.3M | 1.09x to 1.04x |
| gcdsum | 320.1M / 314.0M | 160.0M / 304.9M | 1.03x to 1.00x |
| nestedloop | 231.5M / 147.4M | 310.6M / 164.3M | 0.83x to 0.93x (worse) |
| factorial | 3564.8M / 2119.9M | 2824.8M / 2171.4M | +2.4% cycles (worse) |

| kernel | main | #2175 | vs C, net cycles |
|---|---:|---:|---:|
| digitsum | 436.6M / 62.4M | 166.8M / 28.9M | 3.70x to 1.60x |
| collatz | 289.6M / 96.7M | 167.4M / 51.4M | 2.75x to 1.41x |

Placement sweeps (16 positions) back each cycle figure. Regressions:
nestedloop under #2174, +34% instructions and +11.5% cycles (with the
division gone clang's loop strength reduction lengthens the remainder
chain; `-mllvm -disable-lsr` restores it; Bend stays ahead of C);
factorial under #2173, +2.4% cycles at every placement, cause not
traced; josephus under #2173, +10.8% instructions and no cycles.

Bend's own suite: #2173 identical C on all 17; #2174 identical
disassembly apart from the runtime text; #2175 identical C on 16,
`histogram` changes (`half` becomes a loop) with equal instructions.
Across the tests #2175 makes `List.length` a loop in 16 and
`String.length` in 13. #2175's soundness rests on Nats only growing
under add (both orders hit 2^48 - 1 together); a program that already
dies another way can die at a different point.

Checks, each against main: the native lane (883, no status differs);
the memory check on every test whose C differs; new tests on the
interpreter, C and JS; #2174's formula against the old one on 200M
operand pairs; mutants of #2174 and #2175. Not run: the cluster gates,
CUDA, Linux, x86, `tsc`.

### Sequential against forked

The forked ports win on 14 of 17 at the default thread count (0.20x to
0.49x of sequential; mutual 0.71x). `binarytrees`-par is 2.38x slower
than sequential: 4.36G cycles against 272M, 0.55 s of system time and
113,000 involuntary context switches for 18,000 fork-joins of about
4 us each. Open draft #2164 (another contributor's, "wake only useful
CPU workers") cuts the system time to 0.06 s but the wall stays 2x
sequential. `factorial`-par at one thread is 762 ms against 532 ms
sequential. Neither was dug into.

## 18. symreg explained (2026-11-15)

bend2 main f0cf0a7c, one thread, GPU off, M4, load average 0.94 to 2.
Files in `/private/tmp/bend-opt/sym-work/`. Bend 50.767G instructions /
12.367G cycles, C twin 37.957G / 9.008G (1.37x).

The by-design ladder, C twins taking on Bend's constraints one at a
time (taken branches from the PMU):

| step | instructions | cycles | taken branches |
|---|---:|---:|---:|
| suite twin | 37.96G | 9.01G | 6.29G |
| + Bend's tree (terms, leaves unboxed), C recursion, switch | 42.52G | 9.47G | 6.30G |
| + Bend's if chain and shared-cell test | 46.16G | 11.59G | 8.95G |
| + explicit frame stack in one loop, return by compare chain | 49.17G | 15.20G | 11.15G |
| one function per segment, tail calls, indirect return | 41.83G | 10.08G | 7.04G |
| same with Bend's 10-argument signature | 42.03G | 9.98G | 7.04G |
| Bend with the task path removed by hand | 42.75G | 12.28G | 8.13G |
| Bend main | 50.77G | 12.37G | 8.14G |

The design written by hand costs 1.11x of the twin. Main's distance
from that was implementation: 8G instructions of dead task path (no
cycles), and the layout of the same code (8.13G against 7.04G taken
branches).

Counters (`xctrace`, whole run, G):

| build | instr | cycles | taken | mispredicted | L1D load misses |
|---|---:|---:|---:|---:|---:|
| main | 50.71 | 12.36 | 8.13 | 0.0436 | 0.00003 |
| #2176 | 42.74 | 12.28 | 8.13 | 0.0448 | 0 |
| #2177 | 40.79 | 7.79 | 5.95 | 0.0438 | 0 |
| C twin | 37.94 | 9.02 | 6.29 | 0.0207 | 0.00001 |

Section 14's predictor explanation is refuted: 0.024 mispredictions a
node is under 5% of the cycles, and there are no cache misses. Over 12
variants, cycles against taken branches fits with R^2 0.95 (1.21 cycles
each plus 1.85G); against instructions R^2 0.23. The mechanism
(front-end redirect throughput on this core) is inferred. A leaf
reached by a call costs 4 to 5 taken branches.

Tried by hand and not emitted: results in registers (already so: r0
rides x25 under `preserve_none`); the dispatch as a C switch (same
compare tree); leaves tested first by one range compare (9.08G cycles,
but it rests on clang's layout and on knowing the hot arms);
continuations merged with the operator in the frame (adds nothing over
leaf-first, costs 5.4G instructions); frame size (no dead word).

### Draft PR #2176: a fork-free segment drops the `seq` test on the host

https://github.com/bendlang/bend/pull/2176, branch `opt/fork-free-seq`
(commit 7c5c8c47). `WL_SEQ(F)` is `seq`, or on the host true for a
fork-free segment, so clang drops the test, the task path and the C
frame its calls forced on every entry. `comp.ts` 66,000 ttok, at the
cap. One behaviour change: a fork-free closure body entered with `seq`
clear through a `Clo~apply` that may fork keeps its frames on the
stack.

### Draft PR #2177: a call into a tree recursion runs the callee's returning arms itself

https://github.com/bendlang/bend/pull/2177, branch
`opt/call-site-returns` (commit 3394908c), on top of #2176, worktree
`/private/tmp/bend-opt/sym`. A non-tail call gets the callee's
parameter reads and the returning arms of its entry chain, with the
return turned into a jump to the continuation. `comp.ts` 66,774 ttok.
Three restrictions, each from a measurement on the suite: arms that
call a spin are left out (kmeans +1.9%, raytrace +3.1% instructions
with them); only callees that call themselves twice on one path (lexer
lost 3.1% cycles without it); host only, where the frame is on the
stack.

Instructions against main:

| bench | #2176 | #2177 |
|---|---:|---:|
| symreg | -15.80% | -19.62% |
| queens | -6.33% | -6.33% |
| lexer | -2.78% | -2.78% |
| tree-matmul | +0.37% (worst) | +0.20% |
| the other 13 | within 0.02% | within 0.07% |

Cycles, 16-placement sweeps (min / median / max):

| bench | main | #2176 | #2177 |
|---|---|---|---|
| symreg | 12.19 / 12.63 / 13.42 | 12.15 / 12.43 / 12.72 | 7.80 / 8.18 / 8.42 |
| lexer | 8.41 / 8.45 / 8.95 | 8.07 / 8.09 / 8.13 | same C as #2176 |
| queens | 21.92 / 22.13 / 22.40 | 21.82 / 22.05 / 22.28 | same C as #2176 |

symreg under #2177 is 1.55x faster than main at the median and below
its twin's 9.01G (the twin was not swept). 8 threads, wall: 0.52 s to
0.34 s. On E-cores it is 12.67G against the twin's 10.64G, still 1.19x
behind. queens is not reached by #2177 (`solve`'s returning arms sit
under a nested test).

The koru recursion kernels, scaled up (instructions / cycles, one
placement each):

| kernel | main | #2176 | #2177 | C reference |
|---|---:|---:|---:|---:|
| fib(42) | 17.89G / 2.86G | 16.65G / 2.74G | 13.64G / 2.03G | 7.38G / 1.74G |
| hanoi(29) | 15.85G / 2.88G | 10.76G / 2.32G | 10.22G / 2.08G | 6.45G / 2.20G |
| tak(38,19,9) | 57.07G / 10.07G | 44.92G / 9.75G | 36.26G / 6.11G | 46.71G / 7.14G |

Checks against main: the native lane (883 pass on all three, no status
differs); the memory check on all 905 tests that build for #2176, and
for #2177 on the 51 whose C its final version changes (an earlier
superset on all 905); JS identical on 975 programs; Metal on the 47
tests with a `!` call; two new tests, with hit counts showing the new
paths run. Not run: the cluster gates, CUDA, x86, Linux, `tsc`. Demo C
size under #2177: `pure_hvm5_mini` +3.2%, `proof_typed_eval` +7.4%.

Left open: returning arms below the entry chain (queens), arms that
call a spin, mutual recursion, and the dispatch layout.

## 19. binarytrees and the loop-invariant call (2026-11-16)

Koru's website board (korulang.org/benchmarks, measured 2026-10-25 on
an M2 Pro, koru @a23463927, bend 2.0.5) has binarytrees at Koru 1.9 ms,
Haskell 17.6 ms, bend 144.4 ms, C 360.3 ms. The committed
`results/latest.json` in `korulang/koru-benchmarks` (2026-10-23) still
has Koru at 41.4 ms with its arena port; the website board is newer
than anything committed there.

What changed is in Koru's compiler, not the port's allocator: commit
d021044d7 in `korulang/koru` (2026-10-25, `hoistInvariantLoopPrefix`
in `src/ast_transform.zig`; ruling in
`concepts/frag-invariant-pure-steps-may-hoist.md`) hoists the leading
steps of a `for ! each` body that never read the item and reach no
store, capture or io. `make(13) |> check |> free-tree` then runs once
instead of 1,200 times. Their note: 482 ms to 2.8 ms, "what GHC's
full-laziness does"; `check (make 13)` is loop-invariant, which is also
why Haskell's row is fast.

The same bound for Bend, measured on the M4 with main (one thread, the
suite's Bend port):

| build | wall | instructions / cycles |
|---|---:|---:|
| C reference | 279 ms | 6946M / 1059M |
| Bend main | 71.6 ms | 1639M / 280M |
| Bend with #2177 | about 60 ms | 1478M / 235M |
| Bend with #2031 (fuses `check(make(d))` into `check_make`) | about 40 to 53 ms | 956M / 175M |
| `check(make(13n))` passed into the loop by hand | 1.2 ms | 13.7M / 4.0M |

Not implemented in Bend: a call whose arguments are fixed for the loop,
computed once. Bend's calls are pure, so it is valid in general; to
handle: a loop that runs zero times must not pay for the call (compute
at first use), a call that aborts would abort at another point, and a
boxed result must be shared across turns instead of rebuilt (here it is
a word).

### Draft PR #2180: a call fixed for a loop is computed once

https://github.com/bendlang/bend/pull/2180, branch `opt/loop-fixed-calls`
on nicolas-abril/bend, worktree `/private/tmp/bend-opt/hoist` (commit
40bb8d13, on bend2 main b8a88499). Files in
`/private/tmp/bend-opt/hoist-work/`. `def_fix` runs at the end of
`file_book` on the checked terms, so the C and JS lanes both take it.
`comp.ts` 68,310 ttok (+2,329).

The rule: in a def that calls itself (tail or not), a call whose every
variable is a parameter that each live self call passes back as the
same variable, that runs a def which loops or is not flat, and whose
result is a word or a record of words. The def keeps its body; the arm
that holds the call binds it at the head of its statement and continues
in `k~fix`, a copy that takes the value as a last parameter. One call a
def. Never taken: a call under a lambda, in a partial application, in
an unused `let` or an erased argument, inside a call the emitter
unfolds, with a `!`, a foreign def or a lambda in it, and in an
`@unsafe` def a call that reads a parameter whose type holds an Array
or anything but datatypes.

| binarytrees | instructions | cycles | wall |
|---|---:|---:|---:|
| C reference (`-O2`) | 6,946.0M | 1,053.8M | 276.3 ms |
| main | 1,639.2M | 275.1M | 71.9 ms |
| #2031 | 955.9M | 171.5M | 46.0 ms |
| #2180 | 13.6M | 4.2M | 1.2 ms |

The forked port goes from 165.5 ms to 1.6 ms.

Reach: of 980 programs that build, 6 emit different C. No bench of the
suite, no demo and no Base def changes; the two `binarytrees` ports and
four tests do (`rfc/share_loop` 17.42M to 12.21M instructions,
`reg/array_half_loop`, `reg/array_node_loop`, `compile/literal_reads`).
Those four are regression tests built around a per-turn call (leak and
retention probes) and now make the call once; left unchanged, to be
decided. Compile time: no difference above noise.

Boxed results were measured and left out: 1.3x to 7.4x locally, but a
shared value forces its type hot for the whole program, and an
unrelated loop over the same list type went from 1,796M to 4,898M
instructions (mechanism inferred from `facts_hot`).

Found on the way: in an `@unsafe` def a `+` Array is a shared handle,
so a loop that writes through one handle and reads through the one it
passes back printed 370 where main prints 750 (the equivalent of Koru's
bug; fixed by the type rule above); a call the emitter unfolds drops
its argument, so hoisting it would add an abort. On main, unrelated:
the C and JS lanes disagree on that second case (C prints 100, JS stops
with the Nat message).

Known differences from main: within one statement the fixed call runs
first, so if two calls of a statement both go wrong the outcome can
differ (`adv/known_order_stmt.bend` aborts on main and hangs here); a
call in a fork's branch runs before the fork on the first turn.

Checks: 35 adversarial programs on three lanes (C with poisoned frees,
C at default threads, JS), all equal to main; ten wrong versions of the
pass, each caught; the native lane (883 on main, 884 here, no status
differs; run on the build before two edits that change no emitted C);
JS identical on 1,027 of 1,033, the other 6 printing the same. Not run:
the cluster gates, CUDA, Linux, x86.

Two disagreements between lanes on main, found by #2180's adversarial
programs and reported upstream (2026-11-16, reproduced on main 8c329c1b):
- https://github.com/bendlang/bend/issues/2181: the native lane skips an
  argument that `bend file.bend` and the JS lane evaluate, when the
  call's selector is a literal (`pick(boom(k), 0n, 100n)` prints 100
  natively and stops with the Nat message on the others).
- https://github.com/bendlang/bend/issues/2182: `@unsafe` lets a
  function be a `+` parameter, and the native lane fail-stops when a
  closure with a run-time capture is applied twice (the others print
  the result).
A `+` Array in an `@unsafe` def gives the same answer on all three
lanes on main; the 370 against 750 above was the pass's own bug.

Note (2026-11-16): the machine was restarted and `/private/tmp/bend-opt/`
was wiped. Every scratch path named in this document is gone (hand
edits, twins, tools, adversarial programs, sweep results). The PR
branches were all pushed to nicolas-abril/bend before that.

## 20. Accumulator loops beyond one `Nat.add` call (2026-11-17)

Draft PR #2184: https://github.com/bendlang/bend/pull/2184, branch
`opt/accumulate-more` on nicolas-abril/bend (commit 2707077e, on top of
#2175's e1b6a3e5). Stacks on #2175 and replaces its mechanism: the sum
is a parameter of a second def `d~acc`, built by one rewrite on the
checked terms in `file_book` (`acc_def`), and #2175's emitter code is
deleted. C lane only. `comp.ts` 67,042 ttok (+598 over #2175).

Reach, counted over the checked terms of Base, 908 tests, 18 demos, 17
benches and the 22 koru kernels (defs #2175 does not take):

| candidate | defs | reached | hot |
|---|---:|---:|---|
| one call, `Nat.add`, let-bound or nested | 2 | 1 | none |
| one call, `U32.add` | 101 | 97 | none (96 in tests) |
| one call, `U32.xor` / `Bool.and` / `Bool.or` | 1 / 22 / 1 | - | none |
| one call, `U32.mul`, and, or, min, max, `Nat.min`, `Nat.max` | 0 | - | - |
| one call, `Nat.mul` (unsound) | 6 | - | `Nat.pow`, `Word.to_nat` |
| two or more calls, `Nat.add` | 12 | 6 | `fib`, `pascal`, `coins`, `binarytrees`' `check`; Base `Map.size` |
| two or more calls, `U32.add` | 71 | 34 | none (`symreg`'s `esize`) |
| two or more calls, other operators | 6 | - | `symreg`'s `eval` (mixed operators) |
| affine | 2 | - | none |

42 defs under an add bind their calls with a fork and are not reached.
`hanoi` already passes its sum as a parameter. More shapes and more
operators reach nothing hot; two or more self calls is the part that
pays.

Built: a def that answers `Nat` or `U32` is taken when every non-tail
self call is an operand of a tail add (directly, under nested adds,
under successors, or through a `let` whose name is read once). Each
call takes the sum in turn, the last as a tail call. Left out: other
operators (reach is tests), affine sums, `F32` and `Nat.mul` (unsound),
a fork's calls (carrying the sum would serialise them), defs with mixed
operators (`symreg`'s `eval` with only its add arm carried: +1.3%
instructions), a def in a tail cycle with another def.

Soundness: for `Nat.add` the carried sum is always a sum of some terms
of the outermost call's answer, so both orders pass 2^48 - 1 together;
`U32.add` wraps. Differences from main: the Nat wall is met earlier in
time; a recursion whose only failure was depth no longer fails;
operands run before calls, and calls in sum order; a bound call an arm
never reads does not run in that arm.

One thread, 16 placements, 3 rounds (instructions; cycles as this /
main per placement):

| kernel | main and #2175 | #2184 | | cycles ratio |
|---|---:|---:|---:|---:|
| `fib` | 627.7M | 472.7M | -24.7% | 0.721 to 0.848 |
| `pascal` | 2,569.8M | 1,976.2M | -23.1% | 0.728 to 0.841 |
| `coins` | 653.4M | 519.4M | -20.5% | 0.624 to 0.705 |
| `binarytrees` | 1,639.0M | 1,344.1M | -18.0% | 0.790 to 0.914 |

The kernels #2175 reached keep its numbers. Suite: 15 of 17 emit
identical C to #2175; `histogram` and `symreg` are within 0.01% in
instructions. `symreg`'s cycles drop 13.6% at every placement with
unchanged instructions and textually identical `eval` segments, so
that is layout, not the rule (segment order as the cause is inferred).
176 of 965 programs emit different C.

With #2176 and #2177 (scratch copies with the diff patched on;
instructions / median cycles):

| kernel | main | #2177 | #2177 + #2184 | #2184 alone |
|---|---|---|---|---|
| `fib` | 627.7M / 103.3M | 481.4M / 74.1M | 399.4M / 68.4M | 472.7M / 81.6M |
| `binarytrees` | 1,639.0M / 278.9M | 1,477.0M / 234.9M | 1,191.9M / 214.1M | 1,344.1M / 236.9M |
| `pascal` | 2,569.8M / 455.1M | 2,249.8M / 456.0M | 1,723.3M / 380.7M | 1,976.2M / 350.9M |
| `coins` | 653.5M / 147.1M | 564.1M / 161.0M | 445.0M / 103.2M | 519.4M / 101.2M |

Instructions add on all four. Two findings about the other drafts:
#2177 alone is 9% slower than main on `coins` in cycles (1.036 to 1.115
per placement, at -13.7% instructions); and `pascal` with #2176 runs 8%
more cycles than #2184 alone, at 12.8% fewer instructions (not traced).

The PR edits two existing tests: `tests/io/stack_fault_trap.bend`
relied on a `U32` tail-sum recursion to fault the stack, and
`tests/run/nat_sum_loop.bend` (#2175's) asks for 50,000 steps, which
faults the interpreter and the JS lane on this machine; lowered to
20,000.

Checks against #2175: the native lane (884 there, 886 here, no status
differs); the memory check on the 161 tests whose C differs; JS
identical on 959 tests; Metal on the changed `!` tests; adversarial
programs; 15 wrong versions (11 caught by the new tests, 1 only by a
scratch file, 2 invisible to `#|` lines: taking a fork's call or a call
behind `!` prints the same). Not run: the cluster gates, CUDA, Linux,
x86, `tsc`.

Folded into #2175 on 2026-11-17: `opt/nat-accumulate` now ends at
2707077e and #2175 carries this description; #2184 is closed.

How it differs from main in evaluation, shown on a program whose sum
passes the Nat limit while its innermost call never returns: main never
returns, #2175's first commit and this stop with the Nat message. The
arguments are evaluated before each add in all three; what moves is
when the adds happen (on the way back out on main, on the way in here).

## 21. Mutual tail recursion as one loop (2026-11-18)

Draft PR #2188: https://github.com/bendlang/bend/pull/2188, branch
`opt/flat-tail-cycles` on nicolas-abril/bend (commit 1b5be4ae, on bend2
main 8c329c1b), worktree `/private/tmp/bend-opt/cyc`. `comp.ts` 66,233
ttok (+252).

Count over the checked terms of 966 programs (909 tests, 18 demos, 17
benches, 22 koru kernels): 19 tail-call cycles across defs, 10 in Base
and 9 in tests (all `@unsafe`), none in the demos', benches' or
kernels' own defs. 18 are of two defs, 1 of three; 4 have a non-tail
call inside and are left alone. A forward call to an unfilled `law` is
allowed only for Base's defs or from an `@unsafe` def, so user code
needs `@unsafe` to write a cycle. Base's ten: `U32.show.go`/`.fin` and
`Nat.show.fin`/`.go` (one print in nearly every program),
`String.eq`/`.go`, `Map.diff`/`.fin`, `U32.read.go`/`.if`,
`Nat.read.go`/`.if`, `String.contains`/`.if`,
`String.starts_with.go`/`.if`, `U32.hex.go`/`.fin`,
`String.trim_start`/`.if`. Hot only in `textstats`.

Hand bounds, same algorithm and ownership (instructions):

| program | cycle spelling | one def by hand | #2188 |
|---|---:|---:|---:|
| `textstats` | 205.3M | 192.4M (-6.3%) | 193.2M |
| `isqrt` written with a helper def | 234.4M | 187.8M (-19.9%) | 187.8M |
| `primes` written with a helper def | 165.1M | 112.7M (-31.7%) | 134.5M |

Section 17's 38.0M twin for `textstats` was mostly ownership
(`String.contains` keeps a count on the tail and the pattern and
rebuilds the matched node), which this does not touch.

Design: a head def's spin holds the bodies of the other defs of its
cycle, each once, where their tail calls were (`loop_head`: every other
def of the cycle is named exactly once inside it); a call back to the
head is the self-jump. A spin with several entries and a selector was
built too and rejected: 2.5x the tokens (+624), and clang does not
always thread the selector (`primes` 172.2M against 134.6M, slower than
main).

One thread, 16-placement sweeps (cycles as this / main):

| program | instructions | cycles ratio |
|---|---:|---:|
| `textstats` | -5.9% | 0.907 to 0.961 |
| `isqrt`, helper spelling | -19.9% | 0.869 to 0.875 |
| `primes`, helper spelling | -18.6% | 0.959 to 0.990 |
| `U32.show` x 1M | -7.5% | 0.992 to 1.016 |
| `Nat.show` x 1M | -9.1% | 0.992 to 1.006 |
| `U32.read` + `Nat.read` + `trim_start` on a shared string | -1.8% | 1.032 to 1.068 (not traced) |
| `U32.show` and `Nat.show` in one statement | -6.5% | 1.235 to 1.248 |
| `josephus` | +21.7% | 0.985 to 1.013 |
| `nestedloop` | +6.8% | 0.975 to 1.081 |

The last two are clang inlining the now-flat print into the loop's
function (keeping `spin_Nat_show` out of line by hand restores main's
counts). The 1.24x row is evaluation order: main ran both non-flat
calls first and then the walks; a flat call runs in place (two `let`s
in main's order give main's speed). Bend's suite: all 17 emit different
C (`U32.show`), instructions within +0.002% to -0.11%. 791 of 966
programs emit different C; segments 25,607 to 22,147; C size -0.4% to
-3.3%; emit time unchanged.

Ownership facts identical on 962 of 966 programs; in two the order
change makes `String.eq` own a string it was lent.

Checks against main: the native lane (no status differs); the memory
check on the changed tests, benches and demos; JS identical on 944
programs; Metal on 62 changed programs with `!`; three new tests;
14 wrong versions, 12 caught by the new tests. Not run: the cluster
gates, CUDA, Linux, x86. Not measured with the other drafts.

## 22. #2177 widened (2026-11-18)

Two commits pushed onto `opt/call-site-returns` (3394908c to 9b1dc6ec
to 74a1c357); #2177's description updated. `comp.ts` 67,191 ttok
(#2177 was 66,774). Worktree `/private/tmp/bend-opt/csr`.

- Arms under nested tests (+205 ttok): a test below the callee's entry
  chain is copied with its returning arms when the lines before it only
  name words; those lines run again in the callee when no arm answers.
  An arm that drops (`term_sink`) is no longer copied anywhere (copied,
  `tree-bitonic` ran +10.2% and `tree-radix` +3.7% instructions: the
  out-of-line `term_drop` gives the segment a C frame on every entry).
- The frame's id is stored below the arms (+212 ttok), so an answered
  call neither stores nor pops it. Not done at the callee's own entry
  (there clang vectorises `tak`'s push loop: +5.7% median cycles).

Against #2177 as it stood, one thread, 16-position sweeps (cycles least
/ median / most, G):

| bench | instructions | cycles before | cycles now |
|---|---:|---|---|
| `tree-matmul` | 62.70G to 46.80G (-25.4%) | 7.98 / 8.05 / 8.09 | 5.86 / 5.91 / 5.98 |
| `queens` | 84.13G to 71.10G (-15.5%) | 21.82 / 22.05 / 22.27 | 19.84 / 19.89 / 20.08 |
| `tree-radix` | -0.3% | 14.92 / 15.22 / 15.97 | 14.58 / 14.75 / 14.81 |
| `tree-bitonic`, `symreg`, `merkle` | -0.29%, -0.08%, -0.02% | overlap | |

Other 11 benches: same C. Indirect branches taken: `tree-matmul` 1.889G
to 0.247G, `queens` 0.857G to 0.551G. Scaled koru kernels: `tak` -9.5%
and `coins` -24.2% instructions at the same cycles; `pascal` +14.5%
instructions with cycles 0.927x to 0.987x (`binom`'s frequent returning
arm calls two spins and stays in the callee; the copied tests answer
only a rare arm). 64 of 943 programs emit different C; `tree-matmul`'s
C grows 14.6%.

Share of non-tail calls that end at once in a nested arm (profiling
build): `tree-matmul` 86%, `coins` 50%, `tree-radix` 40%, `queens` 36%.

The two known losses, traced but not fixed:
- `coins` (still about 10% slower than main in cycles, at 35% fewer
  instructions): with the copied block clang lays `ways`' entry out so
  every entry takes one more branch (2.00G to 2.80G taken); and the
  kernel is bound by pushing the first call's result and popping it to
  add. Running the continuation's add at the answering site by hand:
  4.38G to 2.87G cycles (one position). #2175 removes that reload for
  sums.
- `pascal` with #2176: once the `seq` test is gone from `binom~acc`'s
  descent loop, clang vectorises the frame pushes (`st3.2d`, eight
  frames a turn). Forcing them scalar by hand recovers `pascal` but
  makes `hanoi` and `binarytrees` slower at every position, so nothing
  is emitted for it. The cost as failed store-to-load forwarding is
  inferred.

Verdicts on the other widenings: arms that call a spin, under 12 lines
(`pascal` -8.3%, `exprtree` -6.9%, `tree-bitonic` -2.2% instructions,
against `raytrace` +3.1% and `kmeans` +2.0%): not built, worth a
follow-up with a rule on the spin's size. Linear callees (hit rates 1%
to 29%; `lexer`'s loss stands), calls from other defs and mutual
recursion (no hot site), longer arms, a second level: not worth it.
The "tree callee" restriction has a reason (a tree answers at least
half its calls, a list one in n); "no spin" could not be replaced.

With the current #2175 the widening adds nothing on the recursions
#2175 already takes (`fib`, `pascal`, `binarytrees` unchanged; `coins`
+3.3% instructions); its gains are `queens` and `tree-matmul`, which
#2175 does not touch.

Checks against #2177 as it stood: the native lane (no status differs);
the memory check on the 50 tests whose C differs, at default threads
and 8; JS identical on 943 programs; Metal on the 48 `!` tests; a new
test `tests/run/call_returns_nested.bend`; 20 wrong versions, 8 caught,
7 that change only which arms are copied, 3 unreachable, 2 gaps (a `!`
call given arms; arms run with `seq` clear). Not run: the cluster
gates, CUDA, x86, Linux.

## 23. All the drafts together: `opt/integration` (2026-11-18)

Branch `opt/integration` on nicolas-abril/bend, head 60c755f4, on bend2
main 8c329c1b; no PR. One `--no-ff` merge per draft, in this order:
#2173, #2174, #2151, #2161, #2152, #2153, #2188, #2175, #2180, #2162,
#2177 (with #2176), #2154, #2135, #2149 (with #2137). Conflicts only in
`comp.ts` (0 for the first seven, then 1, 1, 0, 2, 2, 3, 8). No draft
left out. Worktree `/private/tmp/bend-opt/int`, files in
`/private/tmp/bend-opt/int-work/`. The machine was not fully quiet
(load 3 to 5); cycle claims have 16-placement sweeps.

Three bugs between drafts, each fixed on the branch in its own commit:
- A. #2175 x #2180, a wrong answer (a775631a): `d~acc` was made without
  `d`'s `@unsafe` flag, so `def_fix` skipped its rule about a parameter
  that holds an Array; a loop that writes `a[0]` and reads it back
  printed 6100 for 3760. Test `tests/run/sum_loop_unsafe.bend`. #2031's
  fused defs are made without the flag too (read from its diff).
- B. #2153 x #2176, fusion silently off (f67950bc): #2176 writes a
  segment's own id into its text, so equal continuations no longer
  compared equal. The fusion key now leaves the id out. queens: 19.88G
  to 18.59G cycles (median, no overlap).
- C. #2135 x #2149, hashmap +32% instructions (74e27d59): #2135 marks an
  Array's word by its C name; #2149 emits a spin's body up to three
  times with the same names, so a later pass's drop hit a read the first
  pass had lent and forced the chain type hot. The marks are cleared at
  the head of each pass.

Seen and not fixed: #2180 un-flattens a #2188 cycle (the `k~fix` copy
leaves the cycle without a head); a helper #2135 emits in place gets no
index bounds from #2149 and blocks #2154's lanes; a def with a `k~fix`
copy loses #2135's borrowed result (the last two inferred).

Geometric means (cycles; one thread; GPU off):

| set | vs C on main | vs C on the branch | branch / main, cycles | branch / main, instructions |
|---|---:|---:|---:|---:|
| 17 benches | 1.251x | 1.006x | 0.804 | 0.764 |
| 15 benches whose twin prints Bend's number | 1.275x | 0.992x | | |
| 22 koru kernels | 1.566x | 1.055x | 0.673 | 0.583 |
| 21 kernels without binarytrees | 1.708x | 1.375x | 0.805 | 0.715 |

Wall time over the 17 benches: 0.804 at one thread, 0.794 at the
default count.

| bench | instructions | cycles | cycles vs C |
|---|---:|---:|---|
| hashmap | -67.0% | -57.2% | 3.77 to 1.61 |
| gameoflife | -53.7% | -42.7% | 1.15 to 0.66 |
| mandelbrot | -34.8% | -41.7% | 1.19 to 0.69 |
| symreg | -20.6% | -36.8% | 1.37 to 0.87 |
| tree-matmul | -26.8% | -27.7% | 0.74 to 0.54 |
| lexer | -31.9% | -26.0% | 1.97 to 1.46 |
| histogram | -30.6% | -22.6% | 1.38 to 1.07 |
| editdist | -25.9% | -21.5% | 1.28 to 1.00 |
| queens | -20.6% | -16.0% | 1.46 to 1.23 |
| bfs | -16.8% | -4.4% | 1.08 to 1.03 |
| tree-radix | -6.1% | -2.8% | 1.22 to 1.19 |
| terrain | -7.7% | -1.3% | 0.99 to 0.97 |
| kmeans | -2.4% | -0.2% | 0.99 |
| tree-bitonic | -8.4% | +2.3% | 0.90 to 0.92 |
| merkle, raytrace, nbody | 0 | 0 (nbody's +5.8% is placement) | 1.24, 1.25, 1.00 |

Kernels (cycles vs C): binarytrees 0.25 to 0.004, digitsum 3.30 to
1.36, collatz 2.69 to 1.42, isqrt 2.20 to 1.53, fib 1.56 to 1.00, tak
1.39 to 0.88, hanoi 1.34 to 0.97, primes 1.46 to 1.01, coins 0.49 to
0.34, pascal 4.40 to 3.64, textstats 4.92 to 4.17, powmod 55.5 to 39.6,
factorial 15.76 to 16.15, nestedloop 0.84 to 0.93, exprtree 1.77 to
1.73.

Which draft moves which bench (instructions, in merge order): #2149
bfs, editdist, histogram, terrain; #2152 then #2154 gameoflife (-15.5%,
-45.2%); #2154 mandelbrot; #2135 hashmap (-62.7%), after #2151 (-9.7%)
and #2161 (-2.5%); #2162 lexer (-26.8%); #2177 queens (-20.8%), symreg
(-19.8%), tree-matmul (-25.6%), tak, hanoi, ackermann; #2175 fib,
pascal, coins, digitsum, collatz, binarytrees (-18.6%); #2180
binarytrees (-99.0%); #2173 the division kernels; #2161 tree-bitonic
(-8.1%), tree-radix, lexer. #2153 and #2188 move no bench's
instructions by more than 0.15% (#2153's gain is queens' cycles; #2188
moves textstats -6.4% and josephus +9.7%).

The known problems in combination: gameoflife under #2152 and #2154
compose (0.573x of main's cycles; 0.875x and 0.697x alone); `coins`'
loss under #2177 is gone against main (0.68x to 0.77x) but #2177 adds
no cycles there; `pascal` with #2176 and #2175 still pays 7% in cycles
for 12.8% fewer instructions; `nestedloop` under #2174 unchanged
(+34.2% instructions, 1.11x cycles, still 0.93x of C); `josephus`
+21.8% instructions at level cycles; two prints in one statement under
#2188 still 1.24x; `factorial` under #2173 +2.5% cycles; `tree-bitonic`
under #2161 +1.3% median.

Cost: `comp.ts` 81,782 ttok (main 65,981, +15,801). Emit time: the 17
benches together +26.3%; `app_slash_boss_3d` 695 ms to 1,352 ms (+95%;
+300 ms at #2162, +248 ms at #2135); `pure_hvm5_mini` +83%. Emitted C:
benches +7.05%, tests -0.33%, demos +0.19%.

Checks against main: the native lane (1,874 tests on both, no status
differs; 32 new tests pass); the memory check on all 998 programs that
build (995 match at one thread, 996 at the default count; the rest are
a test whose foreign C #2161 edited, a network demo that depends on run
order, and one flake); JS identical on 991, the other 7 being #2180's
reach and printing the same; Metal on 49 of 50 `!` tests and 19
programs. `tsc`: two new errors, at #2175's `acc_def`. Not run: the
cluster gates, CUDA, Linux, x86, E-cores.

Tier 2 not built, none merges mechanically: #2031 is broken on main by
itself (it calls `ctr_flds` with the old arguments and `term_map`,
which #2108 removed); #2030 conflicts in `term_any`'s tail rule and
`file_book`, and calls `term_map`; #2148 meets #2135 in `emit_args`'
owned-argument branch (two ownership conventions); #2134 adds a third
`emit_native` variant whose unit name #2135 parses; #1810 conflicts in
`emit_fork` with #2177, #2176 and #2135.

## 24. The koru kernels on `opt/integration`: what is left (2026-11-19)

One thread, GPU off, M4, load 3 to 7. Net of start-up (C 9.52M
instructions / 3.11M cycles, Bend 11.92M / 3.65M). Files in
`/private/tmp/bend-opt/kk-work/`. "Copy" is `opt/integration-koru`
(b870e153 on nicolas-abril/bend): `opt/integration` + #2196 + a 3-line
change to #2175's `acc_def` + main's four commits since 8c329c1b.

| kernel | net cycles vs C: main | integration | copy | what the rest is |
|---|---:|---:|---:|---|
| powmod | 57.83 | 41.23 | 41.23 | the port, then the language |
| factorial | 16.15 | 16.54 | 16.55 | the port, then the language |
| pascal | 4.83 | 3.94 | 3.94 | the port |
| exprtree | 1.96 | 1.90 | 1.90 | the port |
| textstats | 8.08 | 6.63 | 1.64 | Base, fixed (#2196); cons lists against bytes |
| isqrt | 2.30 | 1.57 | 1.57 | the port, then by design |
| collatz | 2.76 | 1.43 | 1.43 | by design (`Nat` tests) |
| digitsum | 3.74 | 1.40 | 1.39 | by design (`Nat` tests) |
| listops | 1.14 | 1.20 | 1.18 | the port and the data structure |
| coprime, gcdsum, josephus, primes, fib, hanoi | | 1.04 to 0.96 | | level |
| nestedloop, wordfreq, tak | | 0.93 to 0.87 | | ahead |
| coins, ackermann | | 0.33, 0.18 | | same work; C pays for deep recursion |
| mutual | | 0.17 | | not the same program |

Geometric means over the 21 (cycles vs C `-O2`, raw / net):

| set | n | raw | net |
|---|---:|---:|---:|
| as measured, `opt/integration` | 21 | 1.381 | 1.386 |
| as measured, the copy | 21 | 1.314 | 1.295 |
| every port respelled (7 changed), the copy | 21 | 0.985 | 0.971 |
| ports as they are, same work only, the copy | 15 | 0.912 | 0.906 |
| respelled, same work only | 17 | 0.907 | 0.899 |
| the same without coins and ackermann | 15 | 1.074 | 1.068 |

Per kernel (16-placement sweep medians, raw):
- powmod: respelled with a two-limb product 2.69x of C; a u64 product
  by hand in the emitted C 1.00x. A C twin with the two-limb arithmetic
  is slower than Bend. `Nat` tests cost 0.8%.
- factorial: respelled 1.60x; u64 product 0.85x.
- pascal: respelled as the reference's recursion 0.93x. The port's
  recursion in C costs 292.4M cycles against the reference's 105.4M.
- exprtree: respelled (the mulmod only) 0.75x.
- isqrt: the iterate bound once 1.23x; without `Nat` tests 0.96x;
  without the divisor-is-zero test 1.04x. Per Newton step 9
  instructions to C's 6 (one `cbz` for the zero divisor, two for the
  limit test).
- collatz: `Nat` tests removed by hand 1.02x (C's loop is branch-free).
- digitsum: tests removed 1.04x.
- listops (1.46x at 100x the iterations): one call site for `runOne`
  1.10x; with an `Array<U32>` like C's stack array 0.58x.
- ackermann, coins: a C twin with the same calls on an explicit stack
  runs 73.0M and 67.4M cycles against the references' 493.6M and
  301.4M; Bend is 1.30x and 1.57x of those twins. The reference's IPC
  falls from about 5 to 0.83 past 800 frames (return predictor,
  inferred).
- mutual: the port folds the two functions into one def; written as two
  defs Bend is 0.96x.

The two-limb spelling the ports could use today (every intermediate
under 2^46):

    def mulmod(+a: Nat, +b: Nat, +m: Nat) -> Nat:
      Nat.mod(Nat.add(Nat.mul(Nat.mod(Nat.mul(a, Nat.div(b, 32768n)), m), 32768n),
        Nat.mul(a, Nat.mod(b, 32768n))), m)

What a primitive would buy (hand edits of `spin_mulmod`, against C):

| emitted for the product | powmod | factorial | exprtree |
|---|---:|---:|---:|
| two limbs (today) | 2.69x | 1.60x | 0.75x |
| 64-bit product, `(a * b) % m` | 1.00x | 0.85x | 0.72x |
| `mulmod`: u64 when both operands are under 2^32, else `__int128` | 1.17x | 0.85x | 0.72x |
| `mulmod`: always `__int128` | 6.9x | 2.96x | - |

`Nat` limit tests, not implemented: the 21 kernels have 310 test sites;
181 have bounds visible in the same C function, of which 172 are
literals clang already folds and 9 are `acc + 0` from #2175. Bend's 17
benches have 12 sites, none hot. All tests removed by hand: isqrt -32%
cycles, collatz -26%, digitsum -23%, hanoi -1.4%. An interprocedural
analysis would reach isqrt and nestedloop only (the others are
accumulators, and `3n+1` is unbounded), and a wrong bound overflows
silently into the tag bits.

On the copy only: `acc_def` no longer emits `Nat.add(acc, 0n)` for an
arm that answers 0 (coins -6.4% instructions, fib -2.9%; cycles
overlap). It belongs in #2175; it has no test in the tree.

Tried and reverted: a bare `udiv` on arm64 (it answers 0 for a zero
divisor, which is `Nat.div`'s rule): isqrt -31.7% cycles, but primes
+9.0% instructions and the powmod / factorial ports +6% / +8%; not
traced.

#2148 and #2134 do nothing for textstats (205.2M instructions either
way): neither reaches a walk that is a cycle of two defs.

### Draft PR #2196: `String.contains` no longer rebuilds the node it matched

https://github.com/bendlang/bend/pull/2196, branch
`opt/string-contains-borrow` on nicolas-abril/bend (e321cae7, on main
9c586f09). `base.bend` only (33,694 to 33,993 ttok, no cap); `comp.ts`
untouched; `repo-gate` passes. `String.contains.at(p, h, t)` tests a
position from the node's two fields, and `String.contains.pre` /
`.pre.if` are a second copy of `String.starts_with.go` / `.go.if` that
only `String.contains` reaches (ownership is one fact per parameter for
the whole program, so a shared walk owns as soon as any caller hands
`String.starts_with` an owned string).

| program (instructions) | main | #2196 | integration | copy |
|---|---:|---:|---:|---:|
| textstats | 205.08M | 97.09M | 172.71M | 43.89M |
| 200 searches in a kept 24,576-char heap string | 3,418.9M | 695.7M | 2,988.8M | 282.1M |
| 200 searches, each in a string built for it | 440.9M | 243.1M | 372.5M | 186.1M |

textstats cycles (sweep medians): 31.38M to 18.55M on main, 27.22M to
9.69M on the integration copy; C 6.46M. All 17 benches emit identical
C; 6 tests differ. Checks: the native lane (no status differs); memory
on the 6; JS identical on 997 programs; `bend file.bend` on all 1,875
tests; `bend base.bend --check-only`; a new test
`tests/run/string_contains_lent.bend`; 10 wrong versions (7 caught by
output, 2 by the checker, 1 by a law). It edits
`tests/base/string_contains.bend` (its `unfold` law names the def's
first step, now `String.contains.at`). A proof that relates
`String.contains` to `String.starts_with` on an unknown pattern by
computation alone no longer goes through; no test or demo has one.

Follow-ups (2026-11-19):
- #2196 simplified (84a62dfe): the second copy of the walk (two defs
  and a law) is one def that calls itself and carries "every char so far
  was the same", `String.contains.pre(p, s, same)`, plus `.at`. A def
  whose only self call is a tail call is a loop on main, so it is faster
  there than the pair: textstats 205.6M / 97.6M / 73.6M instructions
  (main / first commit / now), a kept 24,576-char string 3,419M / 696M /
  385M, with `String.starts_with` owning elsewhere 5,596M / 714M / 403M,
  a built string 441M / 243M / 210M. With #2188 (the integration copy)
  the pair is a loop too and is level or better: textstats 44.6M against
  45.0M, the kept string 282.6M against 384.2M; the flag version peeks
  at both strings before it reads the flag, and the flag cannot come
  first (parameters are matched in order and the first that changes must
  shrink). Spellings that do not keep the gain: `String.starts_with(s,
  p)` on `s` itself (205.6M, nothing); `.at` on the shared
  `String.starts_with.go.if` (124.1M, and 5,206M when
  `String.starts_with` owns elsewhere); the pattern matched in
  `String.contains` itself (109.4M; 2,331M on the kept string).
  `base.bend` 33,942 ttok. Checks rerun: native lane, memory, JS,
  interpreter, a value `main`, seven wrong versions all caught.
- #2175 third commit (81ca8718): the `acc + 0` change above, with
  `tests/run/sum_loop_zero.bend`. On #2175's own branch: coins 519.9M to
  490.3M instructions, fib 473.1M to 461.7M. `comp.ts` 67,091 ttok.
  Native lane and memory check (127 tests whose C differs) clean.
- An observation for #2188: Base's ten tail cycles could be written in
  the same flag style and be loops on main with no compiler change, at
  the cost of that extra step on a mismatch.

#2196 merged into bend2 main on 2026-11-18 as 21968444 (squash), after
the comments on its two helpers were dropped (fc5a04e7; `base.bend`
33,847 ttok). Gates on that head, on the mini cluster: repo 56 / 56,
test 1862 / 1862, ping 83 / 83; perf 124 / 124 in 7 of 11 runs and
123 / 124 in the other 4, the failing cell being `editdist`'s COMPILER
TIME, which sits on the 1.15x limit (0.638 to 0.644 s on the PR, 0.629
to 0.646 s on main) and fails on main at the same rate (3 of 7 runs).
`bend --verdict` on the eight tests that mention `String.contains`
gives the same verdict as main on each. The full `safe` gate was not
run. `opt/integration-koru` still carries #2196's first commit, so it
will conflict with main in `base.bend`.

A form of `String.contains` with no mutually recursive defs was
measured and not adopted: a wrapper around one self-recursive
`String.contains.go(s, p, found)` is level on textstats (73.9M against
73.6M) and 9% slower on a long search that misses (420.8M against
384.7M), because main already fuses `String.contains.if`, a def with
one call site, into its caller's loop. A fully fused single def passes
the text twice and is far slower (202.3M; 5,185M).

#2174 merged into bend2 main on 2026-11-18 as 7124ccff (squash). Gates
on its head merged with main 21968444, twice: repo 56 / 56, test
1864 / 1864, ping 83 / 83, perf 124 / 124. `comp.ts` on main is now
65,995 ttok.

#2173 not merged: the token cap. Main's `comp.ts` grew by 15 ttok after
the two PRs were opened (#2156), and #2173 adds 31, so merged with main
it is 66,026 (66,012 before #2174 went in). Renaming its constant saves
4. Its other gates on that tree: ping 83 / 83, perf 124 / 124 in the
last run, test 1865 / 1865 when the run completed; `bend --verdict` on
its new test checks. The cluster was unstable during these runs (a
killed run left stuck ssh masters, closed by hand; main's own test gate
read 1863 / 1864 once), so #2173's test and perf gates want one clean
rerun once it fits.

## 25. The Perceus set on Bend (2026-11-19)

Ports of `rbtree`, `rbtree-ck`, `deriv`, `cfold` and `nqueens` (Koka's
`test/bench`, commit b66091b2), on branch `bench/perceus` of
nicolas-abril/bend (commit 50e89cd6, `bench/perceus/<name>/main.bend`
and a README; no PR; not in `gates/repo.ts`' allow list). Measured on
bend2 main c512ce2e, M4, one thread, GPU off. Scratch in
`/private/tmp/bend-opt/pc-work/`. No compiler change.

References built here: clang++ 17, ghc 9.12.1, ocamlopt 4.10.2+flambda,
swiftc 6.2.4, java 21, lean 4.36 (rbtree and rbtree-ck only). Koka is
not installed, so its reuse counts are inferred from a C twin and from
Lean.

`rbtree` has two spellings. Checked: `ins` takes the comparison with the
root key as a parameter and looks one level down in its patterns (Base's
`Map` idiom). `@unsafe`: the Koka shape, where `ins` hands the
comparison to helpers that call back. `rbtree-ck` keeps every fifth
tree, as every reference does.

Cycles in G (least of 5 interleaved runs; instructions in brackets):

| build | rbtree | rbtree-ck | deriv | cfold | nqueens |
|---|---:|---:|---:|---:|---:|
| Bend main, checked | 8.32 (21.86) | 14.38 (74.02) | 2.55 (12.32) | 0.190 (0.765) | 3.92 (11.14) |
| Bend main, `@unsafe` shape | 2.76 (11.23) | 10.24 (48.91) | | | |
| opt/integration | 7.99 / 2.73 | 13.93 / 10.27 | 2.26 | 0.187 | 3.86 |
| #1810 | 3.65 / 2.29 | 13.19 / 9.85 | 2.56 | 0.116 | 3.91 |
| C++ | 0.90 | no working version | 1.62 | 0.534 | 1.59 |
| OCaml | 2.20 | 6.46 | 2.84 | 1.05 | 2.79 |
| Lean 4.36 | 3.73 | 4.70 | | | |
| Haskell | 3.49 | 29.05 | 4.39 | 0.79 | 16.59 |
| Swift | 21.05 | 19.89 | 3.10 | 2.78 | 4.31 |

Peak memory, MB: rbtree Bend 258, C++ 195, Lean 164; rbtree-ck Bend
3,677 checked and 2,581 `@unsafe`, OCaml 1,400, Lean 1,161; deriv Bend
384, C++ 890; nqueens Bend 95, C++ 145.

Not like for like: C++ `rbtree` is `std::map` (mutable, iterative); C++
`deriv`, `cfold` and `nqueens` never free; OCaml, Haskell and Java do
not free rbtree-ck's 840,000 checkpoints. No port does less work than
its reference.

The 14 integrated drafts move this set by 1% to 11% in cycles. The
costs are new ones. Ranked:

1. A unique node of a type that is shared anywhere. Once a type is
   copied somewhere, every node sits behind a separately allocated
   count cell. Opening a unique node frees the count cell out of line
   (`span_fade`), frees the node before the recursive call, allocates
   a node after it, and allocates a new count cell out of line
   (`rfc_wrap`). rbtree-ck with no tree shared (same program, same
   type) builds in 35.82G instructions / 6.53G cycles against 10.99G /
   2.70G for the uncounted type: 3.3x and 2.4x. Real sharing adds only
   5.0G / 1.06G. Hand edits: both helpers inline -20% instructions /
   -15% cycles; the node kept in place with its count cell -17% / -9%.
   A C twin with Koka's layout (count in the node, in place when
   unique) builds in 7.33G / 2.12G against Bend's 40.78G / 7.59G.
   #2114 covers the take (-10% instructions); the rest is new. Affects
   rbtree-ck, deriv, nqueens.
2. Checked compare-then-descend. The match opens every nested pattern
   (both children, five loads each) before it tests the selector;
   scrutinees follow binder order and the termination rule wants the
   shrinking parameter first, so the source cannot reorder them. With
   the selector first (needs `@unsafe` today): 21.87G to 13.07G
   instructions, 8.28G to 5.30G cycles. The checked spelling against
   the `@unsafe` shape: rbtree 1.95x instructions and 3.0x cycles. New
   (match column order); the helper-that-calls-back half is the
   language.
3. A node rebuilt around a recursive call: freed before, allocated
   after, one frame a level. #1810: rbtree `@unsafe` 1.20x, checked
   2.28x, cfold 1.63x in cycles. Its gaps are new: arms whose result
   feeds another def (`balance_left(ins(..))`, about half the levels)
   and shared types (nothing on rbtree-ck). The design by hand is about
   1.84G cycles for rbtree's build against #1810's 2.23G and main's
   2.70G.
4. Cache aliasing in the allocator. Carving fresh 64-byte cells 9 words
   apart instead of 8, nothing else changed: checked rbtree 8.41G to
   4.40G cycles (median of 16 placements, no overlap, 1.84x to 1.92x)
   at identical instructions. The mechanism is inferred. An in-place C
   twin is hit as hard (4.0G at strides of 4 and 8 words, 2.5G at 3, 5,
   6, 7 or 9), and most of #1810's 2.28x on checked rbtree is this
   effect going away. No other port gains. New.
5. A count added before a helper call and dropped in the helper's arm.
   nqueens' `append_safe` adds a count to `xs` before every `push` and
   `push` drops it in the arm that does not cons: 59.8M atomic adds and
   59.8M `term_drop` calls where 4.67M are needed. Moving the count
   into the arm that conses: -35% instructions, -19% cycles. New.
6. Inspecting a shared node copies it (the colour tests, the checked
   spelling's lookahead), and the rebuilt identical node is not
   recognised as the original: 33.2M and 49.1M nodes copied in
   rbtree-ck where 25.2M are needed. Memory; time not bounded. New.
7. The generic drop on tree nodes: 234 instructions a node in
   rbtree-ck (16% of instructions, 23% of cycles) and 135 in deriv
   (21%, 25%) against about 43 by hand. #2151 covers lists only.
8. A def that hands its parameter back rebuilds it (`is_red`): rbtree
   `@unsafe` -4.6% instructions, rbtree-ck -9.4%. #2148.
9. By design: the reference encoding (+0.22G cycles on rbtree), count
   cells as separate cells (+39% cycles on nqueens' twin, +55% on
   rbtree-ck's), the 64-byte class for a five-word node (memory only),
   frames.

Also: main regressed on checked rbtree-ck since #1810's base (74.0G
against 67.5G instructions); inlining `span_fade` by hand gives 66.8G
(the out-of-line take read as coming with the #1954 fix, from a comment
in `comp.ts`). cfold: Bend is ahead of every reference. deriv without
its final drop is 1.14x to 1.19x of C++. The `Nat` limit test is on no
hot path here.

Not checked: Koka itself; PMU event counts; E-cores, x86, Linux; more
than one thread. Sweeps cover cause 4, #1810 on checked rbtree and the
`is_red` edit; other cycle figures are one placement backed by an
instruction change.

## 26. Nodes of a shared type: four steps (2026-11-20)

Draft PR #2207: https://github.com/bendlang/bend/pull/2207, branch
`opt/shared-node-reuse-split` on nicolas-abril/bend (dd56b9ec, four
commits, on bend2 main 0e2f38f7); the same tree with its working
history is on `opt/shared-node-reuse`. Worktree
`/private/tmp/bend-opt/rc`, scratch in `/private/tmp/bend-opt/rc-work/`.
`comp.ts` 67,546 ttok (main 65,995).

The mechanism, as read from `comp.ts`: a type becomes hot when a value
of it is used more than once, is a boxed Array element that is read, or
is reached through polymorphic code; all its constructors and the types
of their fields then get the `ctr` fact. A count cell is a one-word
cell holding `loc << 24 | count`, and a term with `RFC_BIT` names the
cell. `rfc_seal` wraps an unwrapped node at every store into a hot
constructor (a shared node's fields are never written, so they must be
countable already). `ctr_take` copies the fields out and runs
`span_fade`: at count 1 it frees the cell and hands back the node as a
spare, otherwise it adds a count to each field and drops the reference.
`span_fade` has been out of line since #1954 for a reason that applies
only to the device. A spare is a C local of the arm, so it stops at a
call: `emit_fork` flushes it before pushing the frame. `term_drop` is
one generic pointer-reversing walk.

Bounds by hand on `rbtree-ck-unsafe` (49.0G instructions): the take and
the wrap inline -19.8%; the count cell kept with its node about 0 alone
and +4% on top of that (a wrapped unique node costs more to carry); the
unique node kept in place across the call -5.6% alone, -7.3% after the
built steps, with no cycles; `is_red` through the reference -9.1%;
`balance1` / `balance2` taking a grandchild only when it is red -24.5%
(the largest: `balance1` runs 42M times, 37.8M on the fall-through row,
each taking and rebuilding two grandchildren it does not change); a
shape-aware drop -10.9%; nqueens' count moved to the arm that conses
-35%.

Built, in that order (instructions G after each commit):

| | main | 1. arms | 2. + inline | 3. + drop | 4. + lend |
|---|---:|---:|---:|---:|---:|
| `rbtree-ck` | 74.38 | 38.41 | 33.20 | 30.94 | 30.84 |
| `rbtree-ck-unsafe` | 49.25 | 33.03 | 27.91 | 25.65 | 25.55 |
| `deriv` | 12.32 | 12.30 | 12.09 | 10.89 | 10.89 |
| `nqueens` | 11.14 | 11.14 | 10.94 | 8.36 | 6.89 |
| `rbtree` | 21.86 | 14.65 | 14.65 | 14.65 | 14.65 |
| `comp.ts` ttok | 65,995 | +638 | +78 | +442 | +393 |

1. An arm that re-forms its node keeps it whole: a constructor holding
   exactly the arm's fields in place is the scrutinee (`arm_self`); if
   every path then uses the scrutinee and no box field is used for
   anything else, the arm reads its word fields through the reference
   and takes nothing. An arm that opens with a match on a first
   enumeration field is split by that field.
2. `span_fade` and `rfc_wrap` inline on the host (the take is #2114's
   change, credited); a constructor with static nodes that is not hot is
   read in place.
3. `term_sink` goes to a recursive `term_fall` on the host: the node is
   freed at once, the spine field loops, the others recurse, a child's
   decrement is inline; past 64 levels or for a non-constructor it falls
   back to `term_drop`.
4. A flat non-looping def is lent an owned box its caller still uses: a
   second copy of the def adds the count only where it owns the box.

Cycles over 16 placements (least to most, G):

| port | main | #2207 | per placement |
|---|---|---|---:|
| `rbtree-ck` | 14.40 to 14.56 | 6.46 to 6.58 | 2.20x to 2.25x |
| `rbtree-ck-unsafe` | 10.37 to 10.44 | 5.80 to 5.84 | 1.78x to 1.79x |
| `deriv` | 2.49 to 2.54 | 2.25 to 2.32 | 1.07x to 1.13x |
| `nqueens` | 3.91 to 3.93 | 3.16 to 3.19 | 1.23x to 1.24x |
| `rbtree` | 8.26 to 8.40 | 2.53 to 2.71 | 3.07x to 3.27x |
| `rbtree-unsafe` | 2.73 to 2.78 | 2.22 to 2.26 | 1.21x to 1.25x |

Of checked `rbtree`'s 3.1x, 1.6x to 1.7x is the change and the rest is
section 25's cache aliasing going away (the PR build runs the same at
both strides). Peak memory: `rbtree-ck` 3,677 to 2,033 MB,
`rbtree-ck-unsafe` 2,581 to 2,033 MB. After the PR `rbtree-ck` does the
copies, increments and decrements of the hand-written twin (25.2M /
49.1M / 74.3M); what is left is 126.8M node allocations against 29.4M
and 134.4M count cells against 29.4M (the node kept across the call).

Bend's suite, instructions: `hashmap` -20.1% (steps 2 and 3; cycles
9.59 to 9.80G down to 8.90 to 9.09G), `lexer` -0.57% (with a median
2.7% more cycles, inside main's placement spread, not explained),
`bfs` +0.24% (worst), the other 14 within 0.26%. Koru kernels within
0.4% apart from `binarytrees` -1.8%.

Regressions met and fixed on the way: `kmeans` +21% (an arm that drops
the node on one path traded an inline free for a generic drop; fixed by
the every-path rule), `histogram` +116% (an inline decrement in
`term_sink` stopped clang inlining four spins), `lexer` +2.9% (this is
#2114's inline take by itself, on 834M takes of a static-only
constructor; fixed by the read in place). Two leaks in step 4 (a
closure in the lent copy capturing the lent box as lent, found by the
memory check on `tests/io/chan_shared_node`; an operation whose C
template names its operand twice). All fixed before the PR.

Checks on the PR's tree against main: the native lane (890 ok, no
status differs, 8 new tests); the memory check at 1 and 8 threads on
913 tests; Metal on 45 `!` tests; JS identical on 913 tests; nine
adversarial programs (now `tests/rfc/arm_reform*`, `lend_flat*`,
`drop_fall`) on all lanes, with ASan and TSan on the host ones; 22
wrong versions, 18 caught and 4 that only change speed. Not run: the
cluster gates, CUDA, Linux, x86. On main, not this change: TSan reports
a race in the scheduler (`monk_step`'s atomic write against a plain
read in `row_grow`).

Not built: the node and its cell kept across the call (no cycles in the
bound); the count inside the node. Twins for the latter, `rbtree-ck`'s
build: count in the node 6.72G / 2.12G; Bend's layout with the cell
kept 9.01G / 3.35G; the PR 21.23G / 4.29G; main 40.84G / about 7.5G.
So the layout is worth about 1.3x instructions and 1.6x cycles there.
What depends on the separate cell: unique values pay nothing today; a
2-field node would go from 2 to 4 words and a 4-field one from 4 to 8;
Arrays have no room for a header (blocks hold exactly 2^c elements and
are split in place); static nodes would need immortal counts; devices
read a cell with a plain load; a count in the node dirties cache lines
that are read-only across threads today; `rfc_seal` at every hot store
(886M in `rbtree-ck` after the PR) and the wrapped / unwrapped duality
would go.

#1810 against this on `rbtree` (instructions / cycles): main 21.89G /
8.51G, #1810 19.30G / 3.83G, #2207 14.67G / 2.71G; on `rbtree-unsafe`
11.24G / 2.83G, 9.12G / 2.38G, 10.42G / 2.32G. They are independent and
should compose. #1810 refuses any hot constructor (`ctr_hole`).

## 27. Match column order, and the allocator's aliasing (2026-11-20)

Draft PR #2211: https://github.com/bendlang/bend/pull/2211, branch
`opt/match-columns` on nicolas-abril/bend (1f239512, on bend2 main
0e2f38f7), worktree `/private/tmp/bend-opt/mc`; the same change on top
of #2207 is `opt/match-columns-stacked` (3051c63b, no PR). Files in
`/private/tmp/bend-opt/mc-work/`. `comp.ts` 68,120 ttok (+2,125).

Where the order is fixed: `bend.ts`' `match_flatten` turns the rows into
a tree of matches in binder order, and a constructor row makes its
column strict even under an earlier catch-all, so both children are
opened before the selector is reached. But at every match the emitter
holds all pending arguments as evaluated words or boxes, so it can test
a later word first and can decline to open a box whose arms all
rebuild it: no change to `bend.ts` is needed.

Two rules in `emit_match`:
- `mat_eta`: a match whose every arm re-forms its node (and uses it once
  on every path if owned, at most once if lent), with the arms then the
  same term, does not open it. An arm that first matches the node's own
  enumeration field counts as one arm per value.
- `mat_cols` / `mat_pick`: a later `Bool`, `Cmp` or field-less argument
  (or such a field of a one-constructor record) is tested first when,
  for some value of it, the box match would then satisfy the first rule.

Bound by hand (an `@unsafe` selector-first `ins` transplanted into the
checked build's C): `rbtree` 21.89G to 13.09G instructions on main,
14.67G to 11.63G on #2207.

| program (instructions) | main to #2211 | #2207 to #2207 + #2211 |
|---|---:|---:|
| `rbtree` | 21.89G to 12.15G (-44.5%) | 14.67G to 11.28G (-23.1%) |
| `rbtree-ck` | 74.15G to 47.72G (-35.6%) | 30.59G to 26.89G (-12.1%) |
| `hashmap` | -1.0% | -1.2% |
| `tree-radix` | -2.3% | -2.7% |
| `tree-bitonic` | -0.39% | -0.33% |

`rbtree` cycles, 16 placements (least / median / most): main 8.68 /
8.90 / 9.73G, #2211 6.23 / 6.44 / 6.94G; at the odd stride main 5.14G
and #2211 3.64G median (1.41x, level with the hand bound); on #2207
3.10G and with #2211 2.61G median (1.19x). Reach: 35 of 979 programs
emit different C, through 32 defs, 8 of them in Base (`Map.ins.go`,
`Map.get.go`, `Map.has.go`, `Map.pop.go`, `Map.upd.go`,
`String.contains.pre`, `String.order.go`, the lent copies of
`List.merge.go`). No suite bench gets worse. Emit time +0.1 to +0.2 s
(1.4x to 2.1x) on programs that use `Map`, from the repeated arm
comparisons. 18 wrong versions: 8 caught, 4 that only change speed, 6
not caught (each only made the rule fire less in every test program;
one, a record-index error, would miscompile a record with two same-type
enumeration fields of a particular shape, which no test has). Memory
check on the 36 changed programs at 1 and 8 threads, lanes, Metal on
the one changed `!` test. Not covered: a selector tested after a match
on another non-box argument; an enumeration two tuples deep.

The aliasing: across the 7 Perceus ports, the 17 benches and the 22
kernels, on main and on #2207, only main's checked `rbtree` is slower
at the normal stride (1.74x to 1.92x); it is 0.97x to 1.00x on #2207.
Several programs are faster at the normal stride, with 25% to 66% less
memory (`hashmap`, `tree-radix`, `deriv`, `tree-bitonic`), so an odd
stride would cost them. Mechanism, measured: L1D set conflicts. The
P-core L1D is 8-way with a 16 KB way (a dependent chain over K lines
16 KB apart costs 0.9 ns a load up to K = 8 and about 5 ns from K = 9).
On main's checked `rbtree` an insert opens about 58 cells with 19.3 of
them in one set on average (99.7% of inserts put more than 8 in one
set); 2.3 at the odd stride, 2.5 on #2207. #2070 does not remove it.
Nothing built.

A use-after-free in #2207, found by these checks and reproduced: a type
with an erased field before its boxed children (`EN{-n: Nat, l: E, b:
Bool, k: U32, r: E}`) with the lookahead insert dies with "memory
fault" on #2207 (also under `-DBEND_POISON`) and prints 467313141 on
main and the interpreter. Reproducer
`/private/tmp/bend-opt/mc-work/bug/e2.bend`. Sent back for a fix.

#2207's use-after-free fixed (2026-11-20): commit e34e9cea on
`opt/shared-node-reuse-split` (a fast-forward; `opt/shared-node-reuse`
at cd568cdd, the same tree). Cause, traced: step 1's rewrite of an arm
(`arm_self`) is memoised for a live field binder entered through
`term_open`, but an erased binder is entered by `emit_body` with a
fresh variable, and the body recomputed from it lost the rewrite while
the scrutinee's uses had been counted on the rewritten body; the node
was dropped on the path that still used its fields. With the erased
field after a live one the compiler crashed instead. Field slot
arithmetic was correct. Fix: in box mode a field binder's lambda
returns the rewritten body whatever variable enters it (+42 ttok,
`comp.ts` 67,588). Nine tests in `tests/rfc/erased_*` (erased fields
first, middle, last, two, adjacent, around a colour split, in a record
and a sum, and the reproducer) fail on dd56b9ec and pass on the fix.
The fix changes the C of no earlier test, no Perceus port, bench or
kernel, so #2207's numbers stand. Reproducer checked by hand on the
fixed compiler: 467313141 at -O3 and under `-DBEND_POISON`.

## 28. Parallel CPU and GPU lanes (2026-11-20, first pass, partial)

Branch `bench/par-measure` on nicolas-abril/bend (a88f12d6): the
measuring tools (a run timer with P-core share, thread-scaling and A/B
runners, a per-thread counter patcher for the emitted C, a Metal split,
a C twin of the forked binarytrees tree, wait-loop edits) and the raw
results. The M4 scaling run was killed by the harness when the machine
ran out of memory (other sessions' jobs); the M4 table, the comparison
of main / `opt/integration` / #2207 in parallel, the M4 bounds and the
full GPU table were not measured in this pass.

The scheduler, as read from `comp.ts` (main 0e2f38f7): turn-based, not
work stealing; a task is dealt once and never moves. A parallel `let`
outside `seq` mode allocates a join node and one task node per call;
inside `seq` mode forks run inline with stack frames. The first fork
deals the tasks, opens the pool (threads are created once) and runs the
rest of the program in turns: grow turns (each worker claims a row of
128 rings and runs forking tasks until every ring has one), then a
drain turn (workers claim slices of rows; each ring's tasks run to
completion with `seq` = 1). A join's continuation runs on whichever
thread delivered its last child, and new forks there go to the next
turn. Every turn is a broadcast to all workers; every wait is 128
`sched_yield`s then a condition wait. Joins never block; only the turn
barrier waits. A `!` call with the GPU on runs Metal passes (3 command
buffers in flight, 5 dispatches each) until the frontier is empty.

Counters on main, default 10 threads (loaded machine, so counts only):
13 of the 17 benches run one grow turn and one drain turn (256 leaf
tasks, drain efficiency 0.96 to 0.99), so what they lose in parallel is
work inflation (efficiency cores, contention), not scheduling
(inferred). Multi-turn: histogram 384 turns at efficiency 0.48,
`pure_par_sort` 128 at 0.48, kmeans 77 at 0.67, tree-bitonic 186 at
0.70. 13 of the 17 forked koru ports expose only 8 leaf tasks for 10
threads (the ports' fork depth). Forked binarytrees: 1,200 grow and
1,200 drain turns, 18,000 joins, efficiency 0.13; each tree's drain
turn is about 135 us, of which one 65 to 260 us task (the check and
the next step of the loop, sequential after the join) is the critical
path; 545,000 yields against 297 condition waits.

Perf gate on the cluster, main, 3 runs: PAR-CPU level with its pins
(0.92x to 1.04x) except kmeans at 1.4 to 1.8 s against a 0.83 s pin
(SEQ level); the gate runs PAR-CPU at 16 threads on the 10-core minis
(its thread count rounds up to a power of two, while its comment says
under). The GPU wins gameoflife, mandelbrot, merkle and nbody (8x to 13x
over PAR-CPU), raytrace 2.5x, kmeans 2.2x; the CPU wins bfs, editdist,
hashmap, lexer (6.4x), queens (3.2x), symreg, tree-bitonic,
tree-matmul. tree-radix fails to build on the gate's nodes in every
mode, and histogram's PAR-GPU cell too, in 3 of 3 runs, though both
build locally; not looked into.

x86 (one Ryzen 7 5800H laptop, 8 cores / 16 threads, Linux, while in
interactive use, medians of 3): forked binarytrees never beats its
sequential 200 ms (main 238 / 262 / 306 / 368 ms at 2 / 4 / 8 / 16
threads, 1.9 s of system time at 16); with #2164 235 / 235 / 258 /
250 ms and 0.1 s system. A cutoff does not help (one fork per tree
already costs about 150 us at 16 threads): the cost is per parallel
region, so granularity control cannot fix this program. A C twin of
the same fork tree with a spinning pool reaches 47 ms at 8 threads
(1.8x over its sequential 85 ms, the Amdahl bound, since the check is
sequential). The #2141 reproducer: main 1,159 ms at 16 threads against
a 900 ms sequential run (2.7 s system); #2164 909 ms (4 ms system), so
#2164 removes all of it where there are no efficiency cores.

GPU split (one warm nbody run): 94 ms wall = device probe 21 ms +
loading the pipeline 21 ms + passes 51 ms (GPU busy 32 ms); a cold
first run after a build 1.6 to 3.6 s. No transfer (unified memory).

No CUDA machine is reachable.

Ranked so far: (1) a fixed cost per parallel region (two turns, a
broadcast to all workers, 128 yields each), covered by #2141 / #2164;
(2) the sequential continuation after a join plus Amdahl, with the
continuation possibly landing on an efficiency core on the M4 (new,
not measured); (3) barrier idle in multi-turn programs, no stealing
across turns (new, not bounded); (4) too few leaves in the koru forked
ports (the ports); (5) kmeans PAR-CPU on the cluster (new); (6) the
gate: PAR-CPU oversubscribed, tree-radix and histogram-GPU failing to
build on the nodes (new).

Second pass (2026-11-20): one full round of the M4 thread-scaling matrix
(53 programs x main, `opt/integration`, #2207 x 1, 2, 4, 8 and 10
threads, 651 runs; other processes at or under 2.5 cores at every run;
one round, so no spread) before the harness killed the queue again for
low memory from other sessions. Tools and results on `bench/par-measure`
(55e01687).

Speedup over one thread at 10 threads, main: bfs 7.01x, mandelbrot
6.85x, nbody 6.77x, queens 6.33x, gameoflife 6.28x, symreg 6.21x,
terrain 6.18x, hashmap 6.15x, raytrace 6.15x, tree-radix 5.79x, merkle
5.66x, editdist 5.51x, lexer 5.48x, kmeans 4.92x, histogram 4.56x,
tree-matmul 4.38x, tree-bitonic 3.78x; `pure_par_sort` 1.51x. Every
bench is about 1.98x at 2 threads. At 10 threads about 41% of user time
is on the 4 performance cores, so the threads spread evenly; the
one-turn benches' 6.2x to 7.0x matches 4 P-cores plus 6 E-cores if an
E-core does about 0.55 of a P-core (inferred). The worst scalers are the
multi-turn benches (histogram, tree-bitonic, kmeans, `pure_par_sort`),
with 5x to 15x the system time and switches of the others;
tree-matmul runs one turn and is unexplained. Voluntary switches are 0
everywhere (workers yield, nothing sleeps). Forked binarytrees on the
M4: 70 / 105 / 187 / 185 / 164 ms at 1 / 2 / 4 / 8 / 10 threads against
a 70 ms sequential twin.

Wall time, geometric mean of build / main at 1 / 2 / 4 / 8 / 10 threads:
`opt/integration` 0.805 / 0.808 / 0.794 / 0.806 / 0.784 on the benches
and 0.676 to 0.744 on the koru forked ports; #2207 0.985 to 0.991 on
the benches. The sequential gains carry into the parallel lane intact,
and #2207 shows no interaction with the scheduler.

kmeans' slow PAR-CPU cell on the cluster does not reproduce here (2.10 s
at 1 thread, 0.43 s at 10, while every other bench is 10% to 15% slower
here than on the cluster): something on the cluster's nodes or
toolchain (inferred).

Not done: further rounds; #2164, #2183, cutoffs and P/E placement on
the M4; the full GPU table; a bound for the multi-turn barrier idle.

Third pass, complete (2026-11-20): the queue ran to the end on a quiet
machine (other processes at or under 2.2 cores); results and the
scripts that rebuild and rerun everything after a wipe are on
`bench/par-measure` (7486f3d6; `setup_m4.sh` then `queue_m4.sh`).

Forked binarytrees on the M4 (5 rounds; wall at 1 / 2 / 4 / 8 / 10
threads, system time at 10): main 70.7 / 104 / 147 / 185 / 164 ms
(987 ms); #2164 70.3 / 108 / 127 / 123 / 124 (74 ms); #2183 as main;
#2207 as main; the sequential port 70 ms. At 10 threads main is 0.43x
of sequential and #2164 0.57x. A C twin of the same fork tree: the best
pool reaches 1.26x over its sequential run at 2 threads, so the program
itself allows little; with Bend's wake-and-wait pattern the twin is
slower than sequential at 10 threads. No cutoff beats sequential on any
build: the cost is per parallel region. Where the continuation after a
join runs: 98% of its time on P-cores at 2 threads, 38% at 4, 13% at 8,
17% at 10 (29% with #2164), and the busiest thread per drain turn grows
from 82 to 128 us; about 54 ms of the 164 ms wall is that placement
(inferred from the times). #2141's reproducer at 10 threads: main
821 ms against 788 ms sequential, 1.37 s system, 27% of its stretches
between lets on E-cores; #2164 775 ms, every stretch on a P-core, 6 ms
system.

Multi-turn benches, 10 threads (turns; drain efficiency; barrier idle,
the drain's wall minus its work over the threads; share of wall):
histogram 384, 0.88, 46 ms, 13%; kmeans 75, 0.88, 46 ms, 11%;
tree-bitonic 165, 0.78, 235 ms, 19%; `pure_par_sort` 128, 0.63, 15 ms,
30%. At 4 threads efficiency is 0.84 to 0.98, so the idle appears when
E-cores join (inferred: they finish their claims late). Not wake cost:
removing the yields or spinning never helps. tree-matmul runs one turn
at 0.99 efficiency; its weaker scaling (4.81x) is not the scheduler (its
CPU time grows 1.8x, not traced).

GPU against the best CPU thread count (warm runs; these Metal runs were
not gated on other load, 4.6 to 7.3): the GPU wins gameoflife 15.4x,
nbody 11.7x, mandelbrot 10.3x, merkle 9.8x, raytrace 2.5x, terrain 1.4x,
editdist 1.09x; the CPU wins bfs, tree-bitonic, tree-matmul, symreg,
kmeans, tree-radix, hashmap, queens (3.2x), histogram (3.9x), lexer
(7.3x). A warm run spends 13 to 40 ms probing the device and 2 to 4 ms
loading the pipeline; the rest is passes, with the GPU busy nearly all
of it, so the losers are slow in the kernel itself.

Scaling matrix, 3 rounds (median spread 1.02, 90th percentile 1.12):
as in the second pass to within 2%; tree-matmul 4.81x, tree-bitonic
3.84x. kmeans against its pin commit 386b7fc1 (with that commit's own
source), at 1 / 8 / 10 / 16 threads: main 2,053 / 418 / 377 / 385 ms,
the pin 2,094 / 462 / 435 / 427 ms: no regression here at the gate's 16
threads, so the cluster's 1.4 to 1.8 s is the nodes or their toolchain
(inferred).

Ranked: (1) a fixed cost per parallel region, covered by #2141 /
#2164 (binarytrees at 10 threads 164 to 124 ms, the reproducer to its
sequential time, system time 0.99 to 0.07 s); (2) the continuation
after a join runs on whichever thread finished last, often an E-core,
about a third of binarytrees' wall: new (keep the continuation on its
original thread, or prefer P-cores for it); (3) barrier idle in
multi-turn programs, 11% to 30% of wall: new; (4) Amdahl in
binarytrees itself (1.26x at best); (5) the koru forked ports' fork
depth; (6) kmeans on the cluster only; (7) the perf gate (16 threads on
10 cores; tree-radix and histogram-GPU failing to build on the nodes).
#2104 and #2183 have no measurable effect on these programs.

## 29. PGO as a bound, and `queens` (2026-11-21)

Branch `bench/pgo-queens` on nicolas-abril/bend (e4ee4bcb): the PGO
scripts, `setup.sh` / `queue_all.sh` to rebuild and rerun after a wipe,
the `queens` twins, hand edits, respellings and raw results. Measured on
a quiet machine (load about 1, every run on performance cores), one
thread, GPU off; cycles are least / median / most over 16 placements.

PGO (`-fprofile-instr-generate`, a training run on a different input,
`-fprofile-instr-use`) on both Bend's C and the C twins and references;
no BOLT exists for Mach-O. Share of the gap to C that PGO removes:
symreg on main 78% (1.52x to 1.12x), lexer 17% on main and 38% on
`opt/integration`, Perceus deriv 32% to 35%, hashmap 6%, rbtree 5% to
8%, nqueens 7%, queens 3% on main and 7% on integration. The gaps that
stay with PGO on both sides are work: queens, merkle, histogram,
tree-radix, mandelbrot and gameoflife on main, and the koru kernels'.
PGO makes raytrace 13% slower (it puts `spin_nearest` out of line), and
factorial, powmod, nestedloop and primes slower on both sides.

What PGO did where it mattered (read from the assembly): symreg's
`eval` dispatch splits the leaves from the operators and the `seq` tests
leave the hot path; lexer's frame-push loops are peeled by their
profiled trip counts; rbtree inlines `balance_left` into `ins`'
continuation. What a compiler could do without a profile, bounded by
hand: `__builtin_expect` on the `seq` test before a frame push and on a
continuation's task path. That takes lexer on main from 8.46G to 8.11G
(most of the way to PGO) and symreg 13.02G to 12.21G (a quarter of the
way), and does nothing on integration, where #2176 already makes the
test a constant. The rest needs a profile (hot arms, trip counts).

`queens`: C twin 27.19G instructions / 15.21G cycles; main 89.81G /
22.11G (1.45x); integration 71.33G / 18.57G (1.22x). 864.0M nodes;
857.1M frames of 9 words (fuel, sib, cols, ld, rd, full, b2, n2, the
continuation id), 9 stored and 8 read back per frame; no 2^48 tests.

The ladder (C twins, instructions G / cycles G): twin 27.19 / 15.21;
with Bend's argument list (peeled state, bools computed by the caller)
50.25 / 17.05; with the fuel 51.74 / 17.01; with `ret` as a tagged
accumulator 65.71 / 17.58; with Bend's term encoding 69.35 / 17.71; as
an explicit 9-word frame stack in one loop 44.20 / 17.09; as segments
with a table return 76.55 / 19.04; with main's two equal continuations
77.40 / 20.72. So the port's argument list costs about 1.8G cycles and
segments about 1.95G; the fuel nothing. Respelled for current Bend with
a `(sols, nodes)` pair accumulator instead of the tagged `Stats`: main
79.81G / 18.84G (-15% cycles), integration 62.45G / 17.70G (-4.7%), the
largest single item. Static argument transformation (`full` kept out
of the frame): nothing.

Draft PR #2217: https://github.com/bendlang/bend/pull/2217, branch
`opt/queens` (90509f4d). A `let` of U32 operations moves below the next
frame-pushing call that does not read it when its operands are read
after the call; queens' frame drops from 9 words to 7. `comp.ts` 66,427
ttok. Main: 89.82G to 87.57G instructions (-2.5%), no cycles gain
(ranges overlap). On an integration copy: -6.3% instructions, cycles
18.56G to 18.21G (-1.9%). 3 of 975 programs change. Tests
`tests/run/let_sink.bend`, `let_sink_abort.bend`.

Branch `opt/queens-early` (c9575eb5), stacked on #2177, no PR: a call
#2177 answers at the call site pushes no frame, and its continuation
runs in place. Against #2177: queens -13.0% instructions and cycles
19.90G to 19.24G (-3.3%, no overlap); symreg -9.3%; hanoi -18.3%, coins
-17.5%, fib -8.5%, binarytrees -3.6% (instructions). `comp.ts` 67,709
ttok. One bug found and fixed (at 8 threads a call into another def
took the wrong continuation and leaked); restricted to calls with no
frame push and no spin or drop after two regressions (symreg and cfold
+5% without them). All 60 changed programs match #2177 on every lane
with the same live-word counts.

`opt/queens-early` folded into #2177 on 2026-11-21: `opt/call-site-returns`
fast-forwarded to c9575eb5 (7 commits), description updated; `comp.ts`
67,709 ttok.

## 30. Making the `queens` accumulator rewrite automatic: not worth it (2026-11-21)

Branch `bench/acc-rewrite` on nicolas-abril/bend (dbafb7d2): the
counting hook, every hit, the hand edits, the sweeps and a README. No
compiler change.

The two steps that would turn `queens`' `ret: Stats` plus `sols` /
`nodes` into one `(sols, nodes)` accumulator: (1) a nullary constructor
that acts as a constant (`Stat0{}` as `Stats{0, 0}`), letting the arms
merge; (2) a returned record whose fields are only added into
parameters, summed where the child's result arrives.

Reach, from a hook over the checked terms of 1,374 files (Base, the
tests, the demos, the 17 benches, the 22 koru kernels and their forked
ports, the Perceus ports): step 1 holds at every consumer of its type
only for `queens`' `Stats` (in `solve`, `smerge`, `run.fin`), about ten
toy tests and an unreached def of one demo. Base's `Map`, tree-radix's
`Chk`, `Maybe.default` and the rest fail at another consumer. Step 2
has one hot site: `queens`' `solve(..., solve(...), 0, 0)`.

How `queens`' gain splits (16-placement sweeps; cycles G least / median
/ most; load 6 to 9):

| variant | main | gain | `opt/integration` | gain |
|---|---|---:|---|---:|
| port as written | 21.84 / 22.14 / 22.42 | | 18.53 / 18.68 / 18.90 | |
| one continuation (#2153 by hand) | 19.90 / 20.00 / 20.39 | -9.7% | | |
| step 2, `ret` kept | 19.58 / 19.61 / 19.67 | -11.4% | 18.18 / 18.31 / 18.76 | -2.0% |
| step 1 | 18.78 / 18.89 / 19.71 | -14.7% | 17.74 / 17.94 / 18.18 | -4.0% |
| step 2, `ret` dropped | 18.81 / 18.96 / 19.33 | -14.4% | 17.75 / 17.78 / 17.98 | -4.8% |
| both | 18.78 / 18.94 / 19.27 | -14.5% | 17.66 / 17.78 / 17.97 | -4.8% |
| `r1` (respelled by hand) | 18.77 / 18.86 / 19.27 | -14.8% | 17.59 / 17.79 / 17.95 | -4.8% |

Either step alone takes almost all of the gain, so they are not
additive. Of `r1`'s 3.28G on main: 2.14G (65%) is the second return
target (the port's two continuations alternate; #2153 removes it
anyway), 0.39G (12%) the tag test alternating along the path, and 0.72
to 0.75G (22%) straight-line work (fewer words, no tag, no adds of 0).
This also explains the C ladder's "+27% instructions, +3% cycles": its
rung is C recursion, where the return stack predicts one return address,
while Bend returns through an indirect jump to two targets on main. That
these costs are mispredictions is inferred (no branch-miss counter).

Verdict: neither step is worth building (reach is `queens` only; each
is an estimated 1.5k to 2.5k ttok). Respelling the bench gets the same
result in source.

## 31. Representation changes: counted, bounded, one built (2026-11-22)

Draft PR #2218: https://github.com/bendlang/bend/pull/2218, branch
`opt/packed-node-fields` on nicolas-abril/bend (919a53d4). Counts,
scripts and raw results on `bench/representation` (690073a7, with a
README). `comp.ts` 66,856 ttok (+861).

What bend2 already does: non-recursive types are words (a tag word if
there is more than one constructor, then the constructors' fields laid
over each other), passed in registers and frame slots, and boxed only
at a polymorphic position; a one-constructor wrapper is already just
its field. Recursive types are heap nodes with every field in its own
64-bit word, in a block rounded up to a power of two. `def_raise`
raises a def's arity by the lambdas its body opens in every arm, and
`~` templates specialise function parameters.

Counts over 862 checked files, hotness from run-time counters over 63
runnable programs:

| candidate | qualifying | sound everywhere | hot |
|---|---|---|---|
| a sum with a default collapsed, per def | 316 (def, type) pairs, 13 types | | only queens' `Stats` |
| a one-constructor wrapper | 83 types | all already erased | none left |
| currying / arity raising | 5,219 closure sites | | none: no closures in the benches or kernels |
| a list as a buffer | 97 list-like types | | lexer `SCon`, hashmap `Chain`, nqueens `List` (lexer's gap is the encoding, not the list: section 16) |
| a heap node's tag and `U32` fields sharing a word | 20 constructors, 5 where it drops the block size | all 5 | the 4 rbtree ports |
| the same inside a record | 101 of 704 records | | queens, lexer, raytrace, tree-radix; bounded below queens' 3% |

Built: `node_pack` packs a heap node constructor's `U32` and tag words
into words of at most 56 bits (one `U32` per word), only when that
lowers its block size class: rbtree's `Node{color, l, key, value, r}`
goes from 5 words in an 8-word block to 3 words in a 4-word block. A
split showed the gain is the smaller block: sharing the words but
padding the node back to 8 words saved 9.5% of instructions and no
cycles, hence the rule. Excluded: Base's runtime types and any type
foreign C names or takes. Sound because every build and read goes
through `ctr_build` and `node_fields` on host and device, generic
fields are boxes and never packed, and a shared word is below 2^56 so
drop and sharing code see a trivial term.

| port | instructions | cycles, this / main per placement |
|---|---|---|
| rbtree | -13.5% | 0.846 to 0.936 |
| rbtree-ck | -14.8% | 0.614 to 0.778 |
| rbtree-unsafe | -10.8% | 0.917 to 0.978 |
| rbtree-ck-unsafe | -16.1% | 0.638 to 0.893 |

rbtree's peak memory halves (270 to 132 MB). The other 16 benches,
the 22 kernels, their forked ports and the other 3 Perceus ports emit
byte-identical C; raytrace changes one table entry. Checked by hand
afterwards: rbtree 22.32G to 19.35G instructions, peak 269 to 134 MB,
same output; hashmap, tree-bitonic and queens emit identical C. All 13
programs whose C changes (9 tests, 4 demos) and the 2 new tests agree
on C, JS and the interpreter, with 0 live words at 1 and 8 threads;
JS identical on 985 programs; Metal checked. 8 wrong versions: 7
caught by the new tests (2 by the repo's own tests). Not run: the
cluster gates, CUDA, Linux.

#2218 on the cluster gates (2026-11-22, head 919a53d4, two combined
runs): repo 55 / 56 (the token cap: `comp.ts` 66,856), test 1868 /
1868, ping 84 / 84, perf 116 and 119 / 124. In detailed perf runs
interleaved with main (its base 0e2f38f7), the failing cells are the
same on both: cells that fail to build on the nodes (tree-radix SEQ,
PAR and GPU; histogram PAR-GPU; merkle SEQ once on #2218, the checker's
`proofs_3200` once on each), with no cell over 1.15x on either. So the
perf gate is failing on main itself today, and #2218 adds no failure.
Not mergeable until the cap is settled: about 860 ttok would have to be
freed elsewhere in `comp.ts`.

## 32. Equivalence search inside the compiler (2026-11-22)

Draft PR #2221: https://github.com/bendlang/bend/pull/2221, branch
`opt/eqsat` on nicolas-abril/bend (fb5083c8, on main 0e2f38f7); scripts,
raw results and a build with debug counters in the private repo
nicolas-abril/bend-eqsat (eb1dfe8). `comp.ts` 80,977 ttok (+14,982).
Measured on top of the updated integration branch (`opt/integration`
bae64757), as the owner asked: gains must be beyond the open drafts.

Design: a pass on the checked terms in `file_book`, C lane only. A
def's case tree stays fixed; each arm's expression goes into its own
e-graph (hash-consing, union-find, congruence), 8 rounds and 2,000
nodes per arm, 400,000 per build. Rules: constant folding, units,
`Nat.add` commutes and reassociates (as #2175 argues), `Nat.mul`
commutes only, unfolding non-recursive defs, case-of-known-constructor,
fusion. Rules that build new defs or change a type re-elaborate them
through `bend.ts`' own `def_check`: a default constructor dropped when
every match treats `D{}` as `P{0, ..}` (checked by e-graph equality of
the arms), one call site, and fusion of `f(g(ys))` into `f~g`. A static
cost model calibrated by measurement (checked Nat add / mul 2, division
4, heap node 6, recursive call 20; word arithmetic and constants 0).

Against the integration branch (cycles: medians of 16 placements):
`queens` default `Stat0{}` dropped, -5.9% instructions and 17.61G to
16.54G cycles (-6.1%, no overlap); koru `isqrt` iterate bound once,
-21.5% instructions and -19% cycles (forked port -22%); koru
`binarytrees` `check(make(d))` fused (11.96M to 11.03M instructions,
start-up only since #2180). Not found: `fib` (no accumulator rule;
#2175 does it), `pascal` (needs a lemma and a change of variables),
`powmod` / `factorial` (needs a closed form and modular laws),
`String.contains` before #2196 (needs constructor specialisation).
`listops`' one call site gains only at 700 iterations, not as shipped.
On main: `queens` -14.7% cycles, `isqrt` -19%, `binarytrees` 279M to
5M cycles.

Suite against the baseline: 19 of 63 programs change C; nothing worse
than +0.15% instructions; every other cycle median inside its
placement range. Where the cost model disagreed with measurement:
folding a constant divisor in `nestedloop` (clang turns it into a
multiply), sharing word arithmetic in `nbody` (`sim` fell under the
`SPIN_FAR` limit), and sharing a division in `digitsum` on main (+2.7%
instructions, not traced). Compile time +7.9% over the benches and
demos (`app_slash_boss_3d` +8.4%).

Checks: the 162 tests whose C changes print the same as main on C and
in the memory check at 1 and 8 threads; JS identical (the pass is
C-only); Metal on the 4 changed `!` tests; 10 wrong versions, 9 caught
(the repo's own tests miss 4).

The agent's verdict: a general e-graph does not pay (15k ttok and +8%
compile time for three programs). Two rules are worth keeping as small
dedicated passes: sharing a checked `Nat` operation or a division
(`isqrt`), and dropping a default constructor (`queens`).

## 33. The integration branch updated (2026-11-22)

`opt/integration` on nicolas-abril/bend is now bae64757, a fast-forward
from 60c755f4 that keeps every earlier merge and fix. Merged, one
`--no-ff` commit each: upstream main 0e2f38f7 (with #2173 kept in the
form main took and #2174 as merged), #2175's `acc + 0` commit, #2177's
three new commits, #2217, #2207 with its fix, #2211, #2218; then a fix
and interaction tests. No draft left out; #2148, #2134, #2031, #2030,
#1810 stay out. Work files in `/private/tmp/bend-opt/int2-work/`.

A fourth bug between drafts, a wrong answer, fixed on the branch
(2bb1f14e): #2207's arm split by a node's colour read word 0 of the
node, which #2218 now packs with the key, so it took the wrong arm
(`rbtree` did not finish in 50 s). A single `node_word` now computes a
field's read through `node_pack` for both. Tests
`tests/run/mix_pack_split.bend` and `mix_pack_split_shared.bend` fail
without it. Like the first three, the fix is only on the integration
branch.

Two losses between steps, not fixed: lexer under #2207, +2.1%
instructions and about +7% cycles (sweep), from #2207's rule that reads
a static, not-hot constructor in place (putting the inline take back by
hand recovers it; on #2207 alone it costs lexer about 5% of cycles); and
coins under #2177's new commits, +6.2% instructions (coins is level
against the previous head overall).

Geometric means of cycles against C: 17 benches 1.232 on main, 0.994 on
the previous head, 0.991 now; 22 koru kernels 1.418, 1.040, 0.970; 21
kernels without binarytrees 1.540, 1.345, 1.255. Against the previous
head: queens 0.942 cycles (1.156x of C), symreg instructions 0.903, fib
0.763 cycles, hanoi 0.673, textstats 0.326 (#2196); the Perceus ports
geometric mean 0.562 of the previous head's cycles (rbtree 0.267,
rbtree-ck 0.267, nqueens 0.824, deriv 0.839).

Checks against main: the native lane at every merge step; the memory
check at 1 and 8 threads on every test, bench, demo, kernel and port;
JS (5 tests differ, printing the same); Metal on 54 `!` tests (52 pass,
2 fail to build on both). `comp.ts` 87,375 ttok. Emit time: the 17
benches 2.75 s on main, 3.85 s now; `app_slash_boss_3d` 1.12 s to 2.18 s
(+95%). Not run: the cluster gates, CUDA, Linux, x86, sanitizers.

## 34. Two rules from #2221 as small passes (2026-11-22)

Both based on main 0e2f38f7, measured on main and merged onto a copy of
`opt/integration` bae64757. #2221 left open. Raw results in
nicolas-abril/bend-eqsat (`results/extract/`, 13221cc).

Draft PR #2222 (`opt/share-checked-ops`, 01f3f082, +1,550 ttok): a term
headed by a checked `Nat` operation, a `Nat` or `U32` division or
remainder, appearing at least twice in one arm, is bound once at the
arm's head, but only when it contains a checked operation or a checked
operation runs between two of its copies. That condition is what
`digitsum` taught: there the two `Nat.div(n, 10n)` sit next to each
other in the C and clang already merges them (one `umulh` a step), so
sharing in the source only reshaped the loop (+2.7% instructions,
reproduced by removing the second call by hand). In `isqrt` a checked
add between the two divisions posts an error, and clang does not move
code across it. Only `isqrt` is hot among the 63 suite programs:
-21.5% instructions and -18.9% cycles on main, -21.1% and -19.0% on the
integration branch (forked port -20% on both); the other changed
programs are small kernels within about 1% either way. `digitsum`'s C
is now identical to main's.

Draft PR #2223 (`opt/drop-default-ctor`, 55da2692, +3,270 ttok): a
datatype `D{} | P{fields}` with `U32` / `Nat` fields, where every match
on it in every reached def has both arms and `D`'s arm equals `P`'s at
zero fields (case trees compared, leaves by `term_same` after folding
literals and dropping units), and no foreign def or `main` has the type
in its signature. Each def that builds or matches `D` is rewritten and
re-checked by `bend.ts`' `def_check`; if any is refused, nothing
changes. Only `queens` changes among the 63: -5.5% instructions and
22.43G to 19.07G cycles (-15.0%) on main, -5.9% and 17.76G to 16.71G
(-5.9%) on the integration branch. A bug found on the integration
copy: `file_book` runs twice there (for #2180's defs), and clearing the
`fun_of` cache each time threw away #2180's rewrite; the pass now runs
once per file.

Checks for both: the changed tests and suite programs print the same as
main with 0 live words at 1 and 8 threads; JS identical; queens on
Metal; new tests that read their arguments at run time (literal
arguments had let the compiler evaluate the calls and hide the pass);
wrong versions caught by the new tests (the repo's tests miss most of
the drop's). Each pass takes under 2% of `compile_book`.

## 35. #2223 generalised: values nobody reads, per flow (2026-11-22)

#2223 (`opt/drop-default-ctor`, now 6ce6d4ae, fast-forward): the zero
default rule plus per-flow erasure of what nobody reads. `comp.ts`
74,749 ttok (+8,754 over main; the zero-default rule alone was
+3,270). Raw material in nicolas-abril/bend-eqsat `results/general/`
(f4cc4b6).

Count (field-sensitive flow analysis over 1,264 (file, type) records
and 3,377 flows; hot = building or matching defs entered at least 10^5
times): the zero-default rule holds for 5 types (hot: queens); merging
a constructor under any substitution for 18 (hot: queens, and koru
exprtree only if a call is evaluated at build time); dead fields 82
types (hot: cfold, no gain since its `Var` is already packed); dead
constructors 36 (none hot); per flow 250 flows of 96 types, 144 of
them where the whole type fails (hot: the rbtree-ck ports' result
list).

Built: a dead flow (values nobody matches, reads or lets escape) loses
its parameters at the def and at every call; a live flow that builds
one constructor whose other fields are dead carries just that field.
Excluded: foreign defs, `main`'s result, closures, defs used as values,
`!` calls, Arrays, generic positions, values stored in another
constructor, catch-all arms. Every touched def and caller re-checked by
`def_check`; any refusal leaves the program unchanged. Left out:
merging under a substitution (no hot reach), merging with a call
evaluated at build time (unsound: `eval` can stop the program), whole-
type dead fields and constructors (covered by the per-flow form), flows
needing a cloned type (nothing hot).

| program | base | instructions | cycles (median) |
|---|---|---|---|
| rbtree-ck | main | -71% | 14.28G to 8.45G (-41%) |
| rbtree-ck | integration | -59% | 5.48G to 2.13G (-61%) |
| rbtree-ck-unsafe | main | -77% | 10.40G to 2.79G (-73%) |
| rbtree-ck-unsafe | integration | -59% | 5.31G to 2.19G (-59%) |
| queens | as before | | |

Caveats. (1) The rbtree-ck gain is the port's kept trees removed: the
benchmark keeps every fifth tree alive to stress sharing, and nothing
reads them, so the rule removes what the benchmark measures (as #2180
did for binarytrees). (2) A dead value is no longer computed, so a
program that stopped on the Nat limit while computing one no longer
stops there: the native lane then disagrees with the interpreter and
JS, which compute it. That is the class of issue #2181, which open
#2199 (another contributor's) fixes in the other direction, by making
the native lane evaluate an argument a fold would drop. (3) A bug found
in #2223 itself and fixed with a test: its reachability scan skipped
every key named `v`, so a def called only from a `let` value kept its
`D` arm against a type without `D` and crashed the compiler; #2221's
`eq_reach` has the same bug.

Checks: changed tests and programs print the same as main with 0 live
words at 1 and 8 threads; JS identical; Metal on queens and the one
changed `!` test; the zero-default rule's 4 wrong versions caught by
the new tests (the repo's tests catch none); 3 of the flow rule's
guards are not caught by any test (in every case nothing unanalysed saw
the value, or `def_check` refused).

Follow-up (2026-11-22): the owner ruled that a value nobody reads need
not be computed (the lane difference on where a program stops is
accepted for now; #2199 not touched). Counted under that ruling, with
the flow hook extended (nicolas-abril/bend-eqsat `results/general/`,
18d3552); nothing new pays, so #2223 is unchanged at 6ce6d4ae and its
description now states the decision.
- Relaxing #2223's flow exclusions (values stored in another
  constructor, catch-all arms, closures, generic positions, flows that
  keep several fields and need a cloned type): 277 flows hold; the only
  hot one is cfold's `Var{name}`, worth -0.1% (already packed).
- Dead parameters: 3,551, mostly erased type parameters; 38 have heavy
  arguments computed by callers; the only hot ones are rbtree-ck's,
  which #2223 already erases. Dead lets: the emitter already skips them.
- Partially dead code: 16,103 parameters read in only some arms, 960
  with heavy arguments; every hot one is a loop whose exit arm alone
  skips it, so the waste is once per loop, not per turn.
- Computing early only where every value is read anyway: one candidate,
  koru exprtree (`Add{l, r}` as `Lit{addM(eval l, eval r)}`), bounded
  at -21% instructions and -7% cycles on main (-18% and -7% on the
  integration branch); not built (one kernel, several thousand ttok, a
  delicate must-consume check).

## 36. The general observation analysis (2026-11-22)

Branch `opt/observe-general` on nicolas-abril/bend (b995136c, from
main, on #2223's exact `comp.ts`, so its only difference is the new
rule); raw results in nicolas-abril/bend-eqsat `results/observe/`
(d4dc3ce). #2223 stays the PR (6ce6d4ae, description updated with
this section).

Count over 720 recursive flows that are both built and matched: one
fold consumes it and does not escape, 277 (130 where the fold's only
parameter is the structure, so its result can be stored: hot in
binarytrees and exprtree); several folds, 25 (nqueens, symreg; not
storable, each fold takes other changing arguments); a fold plus
something else, 368 (rbtree, cfold, deriv, kmeans, merkle, the tree
benches: not eligible); folds that escape, 50. Producer facts: a field
the same literal at every build, 547 (deriv -0.7% instructions, cfold
-0.1%: not built); a field a copy of another, 24 (binarytrees'
`Node{t, t}`: built); a constructor never built in the flow, 161
(already taken by #2223).

Built: a flow read by exactly one fold `f` carries `f`'s result
instead of the structure (each constructor site becomes `f`'s arm for
it, each call `f(x)` becomes `x`), when `f` has one parameter, is total
and not `@unsafe`, has no catch-all arm, passes each recursive field to
itself exactly once on every path, and the flow does not escape, is
matched only by `f` and stored in no other flow, and every parameter
and let of it is read on every path (the fold's work moves to build
time only where it would have run anyway). Plus the copy fact. Every
touched def re-checked; a refused rule changes nothing.

| program | base | instructions | cycles (median) |
|---|---|---|---|
| exprtree | main | -20.9% | -7.6% |
| exprtree | integration | -18.0% | -6.4% |
| binarytrees | main | 1,638.3M to 11.5M | 280.9M to 3.76M |
| binarytrees | integration | -7.4% (start-up) | overlap |

Only these change against #2223 (plus gameoflife's C, level). Cost
against #2223: +3,926 ttok (78,675), the flow pass about 10 ms slower
on `app_slash_boss_3d`. Its only gain over #2223 on the integration
branch is exprtree, so #2223 stays the PR and the general version is
the owner's choice.

Checks: the 46 tests whose C changes against #2223 on main (50 on the
integration branch) print the same on C, JS and the interpreter with 0
live words at 1 and 8 threads; gameoflife on Metal; a new test
`tests/run/fold_stored.bend` with six trees that must stay trees (each
would overflow a Nat if its fold ran early); wrong versions caught, or
refused by `def_check`. One bug found on the way: both rules took the
same flow (two repo tests printed wrong values); fixed.

## 37. Dead values and observation on the 230-program set (2026-11-23)

Measured on nicolas-abril/bend-benchmarks (230 programs, 10 suites) against
main 0e2f38f7; raw results in nicolas-abril/bend-eqsat `results/observe-230/`
(ecb289d). New branch `opt/integration-observe` (14dc96ad) = integration +
observe-general; one textual conflict, no interaction bug; native lane equal to
integration's on all 1,103 tests, the 82 changed tests 0 live words at 1 and 8
threads. All 506 builds print `expected.txt` (5 runs at 1 thread, 10 threads for
the parallel ports).

Set apart: rbtree-ck(-unsafe) and awfy/storage (values nobody reads); 28
programs where #2180's `~fix` copy hoists the harness's repeated call (all 14
awfy, 9 koka-extra, 5 binarytrees ports) so integration runs one iteration;
and observe's stored fold + `Node{x,x}` collapses the binarytrees ports
(clbg -99.4% instructions): the benchmark no longer builds trees.

| variant | C changes | faster | slower | level |
|---|---|---|---|---|
| #2223 | 6 | 1 (queens -5.4% ins, -15% cyc) | 0 | 3 |
| observe | 23 | 3 (queens, osprey/respelled exprtree) | 1 (linefit-opt +1.8%, layout) | 14 |
| integration | 230 | 161 | 11 | 28 |
| integration+observe vs integration | 23 | 3 | 2 (linefit, layout) | 13 |

observe over #2223 on the new suites: exprtree only (respelled -29.6% ins,
-24.3% cyc on main; -23.4% / -20.4% on integration). Cost: deriv's emit 5 s to
14 s and +1.6 GB bun memory (integration+observe 7.0 GB, over the 6 GB cap
without `BUN_JSC_forceRAMSize`).

Integration's own losses, by merge step: seam-carve-index +57% ins / +71% cyc
(#2149), fannkuch-redux +9.8% / +8.6% (#2149, #2207), osprey/pascal par +14.7% /
+8.4% (#2177), josephus +21.7% ins (#2173 form, #2188), seidel-2d +13.7% ins
(#2188), respelled/factorial +14.1% ins (#2188), raytracer +5.5% cyc (#2175),
wordfreq par +6% (start-up bound).

General rewrites survey (branch `bench/general-rewrites` 4a28c942): families
and counts over the 230; first candidate tail recursion modulo context (126
sites / 39 programs, 57 under shared constructors #1810 refuses), replacing
#2175 and #1810; second, closure elimination as #2162's unfolder on known
lambdas (absorbs #2030).

## 38. Tail recursion modulo context (2026-11-23)

Draft bendlang/bend#2227, branch `opt/trmc` (6d4c03e8, on `opt/integration`;
its own work is `bae64757..6d4c03e8`); measurements on nicolas-abril/bend
`bench/general-rewrites` (2932dc82). comp.ts 88,949 ttok (+1,574 over integration).

Bounds first (instructions, integration): closures in palindrome 81.1G vs 3.53G
for helper defs (23x); affine context on symreg `eval` +13% (a loss: #2177
already handles it, not built); #1810 alone rbtree -11.8%, json -4.8%, lexer
-2.4%, nothing on msort/qsort (shared lists refused).

Built: constructor context = #1810's `Dst~put` destination frames ported onto
integration, extended to shared constructors (hole bit 63, the store seals with
`rfc_seal`), one frame for a chain of holes, packed-word slots (#2218), no
#1810 fork form; operator context = #2175's `acc_def` over U32 add/mul/xor/and/or
and Bool or/xor (not Nat.mul, not F32, not mixed operators).

On the 230 (vs integration, set-apart programs excluded): holes fire in 36
programs, new accumulators in 4; swept wins cfold -27% ins / -46% cyc,
pidigits -3.6% / -29%, rbtree -16% / -11%, kostya/primes -11% / -15%,
finger-tree -11% / -15%, rbtree-del -12% / -13%, clbg n-body -7.6% / -8.5%; no
loss beyond +1.5% instructions on few-ms kernels; cycle "losses" overlapped
under sweeps. Checks: 977 changed tests equal on output, exit code and live
words at 1 and 8 threads; Metal on the 52 changed `!` tests; JS unchanged; new
tests tmc_dest, tmc_dest_shared, acc_monoids (+ #1810's three); 8 of 10 wrong
versions caught (the two missed are #1810's inherited guards). Replaces #2175
and #1810. Next: closure elimination.

## 39. Closure elimination (2026-11-23)

Draft bendlang/bend#2228, branch `opt/closure-elim` (91f2ce71, stacked on
`opt/integration` bae64757; own commits `bae64757..91f2ce71`); results on fork
branch `bench/closure-elim` (9fde286b). comp.ts 91,192 ttok (+3,817).

#2030 / `opt/closure-specialization` (5d04e455) inlined lambda-passing calls into
non-recursive defs at source level; stalled on the cap and on conflicts with
integration (`term_any`, `file_book`, removed `term_map`).

Built: a C-only pre-pass before `file_book`; a call passing a source lambda to a
def `k` calls `k~cN`, which takes the captures first (type-only ones erased),
fills the type arguments, and reduces the lambda where `k` applied it; a copy
reaching `k` again with the same lambda calls itself (a recursion passing its
lambda unchanged is one loop). Limits: one copy per def and lambda, 64 per def,
16,384 terms of copies per def, no def over 4,096 terms; a lambda no smaller
than the copy's own stays a closure. Fixes on the way: cell numbering shift in
copies (U32 read as a box in delaunay-animation's LZW), `emit_args`' lend path
lends only a box. Not built inside #2162's unfolder (emit-time, fuelled, refuses
forking residues; most real lambdas are fork-join continuations).

New suite `closures/` in bend-benchmarks (8056c4b, 14 programs). Instructions,
integration -> this -> helper-def spelling: palindrome 81.6G -> 2.31G -> 3.53G,
wc 60.8G -> 3.60G -> 3.25G, delaunay-animation 114.0G -> 19.95G -> 21.40G,
pipeline 10.24G -> 0.68G -> 0.68G, twolevel 11.48G -> 1.19G -> 1.18G, search
8.84G -> 1.80G -> 1.83G, pfor 22.4G -> 1.24G -> 1.20G, cps 5.56G -> 4.80G ->
4.35G (the copy carries the captured start through every step).

On the 230: C changes in 44 (all parallel-ml), palindrome -34.8% ins / -19.8%
cyc, delaunay -27.2% / -13.0%, delaunay-animation -6.8% / -4.8%; no loss
after 16-position sweeps on 11 programs. C size -12.5% over the 44; emit +19%
on changed programs, +5% on app_slash_boss_3d. Lane equal to integration on
1,107 tests; poison 0 live words on 65 of 67 changed (two behave the same on
integration); Metal on 3 changed `!` tests; 5 of 7 wrong versions caught.
Subsumes #2030; #2162 stays (constants).

## 40. Integration regressions fixed at their drafts (2026-11-23)

Final `opt/integration` 1bae0165 vs main on 244 programs (30 set apart: the 28
#2180 harness hoists, rbtree-ck(-unsafe)): 174 faster, 35 level, 4 slower in
instructions only (cycles level), 1 mixed (respelled/mutual, placement); all
print `expected.txt`. Raw: nicolas-abril/bend-eqsat `results/regressions-244/`
(428d512), and `~/Software/bend-opt-results/`.

- #2149 (72ce6fbb): the mask-free copy's `&&` chain made clang treat it as cold
  (spin_dist not inlined, no vectorisation): one `&` test, entered only when the
  countdown allows 16 steps. seam-carve-index 41.3G -> 24.6G on its own (base 26.2G).
- #2207 (7f9912be, 7309889f): keep loop out of line in `blk_keeps`; a sunk array
  goes `rfc_last` -> `term_drop` directly. fannkuch 38.37G -> 36.57G (main 36.57G).
- #2175 (63cef397): correctness bug in `acc_def` (acc put before a body whose
  types name params by level; eta params all named `x`), which made `facts_hot`
  mark every type hot: delaunay 306 `rfc_seal` sites (main 36), raytracer
  sealed every field. Fixed; raytracer equal to main again.
- #2177 (7beca704): the answer of a call-site test goes to `wb_r` words, not
  `r0` (clang built a select before every miss). pascal-par cycles below base,
  instructions +7% (the `n==0` arm calls spins, still left out of the test).
- Left: josephus, factorial, seidel-2d (+14-22% instructions, cycles level:
  #2188's show loops inlined after the hot loop, and LSR on a visible multiple
  of 8; an opaque barrier restores main's loops); respelled/mutual layout.

All four PR descriptions carry a 2026-11-23 line. Re-merged into integration,
trmc (#2227, 10e538e9), integration-observe (52dc829a), closure-elim (#2228,
d597ab34); lane statuses unchanged on every branch, poison results equal to the
old heads.

## 41. Parallel scaling and array loops (2026-11-23, in progress)

Parallel: `opt/par-exit-seq` 0ce9272b (one line): `FID_EXIT`'s direct path kept
the drain's `seq` bit, so the heap continuation after a drain task (and all
later ones) ran forks inline on one thread. At 10 threads: BFS family 0.46-0.60x,
delaunay 3180 -> 935 ms (main 1025), forked-split delaunay 0.27x. `opt/par-split`
1e100285: lazy task creation (a sequential two-call fork notes its frame; idle
hunters make the owner split its oldest note); unbalanced micro 0.37x (7.8x
scaling), costs +32% cycles at 1 thread on a fork-every-level micro, msort /
seam-carve / triangle-count +3-5% at 10 threads. Not the scheduler: primes
(memory traffic on a 400 MB array), round-based wake-up latency, count-cell
contention on `Array.fork` (bound 1,246 -> 10 ms, no sound general rule).
Results on fork branch `bench/par-split`.

Arrays: draft #2233 (`opt/array-lanes` 70588988): on integration most PolyBench
kernels are at or below C (the gap on main was the index masks, removed by
#2137/#2149). Built: bounds for strided and downward counters; lanes over one
read-only array (extends #2154). correlation 0.33x, covariance 0.32x, cholesky
0.40x, lu 0.57x, ludcmp 0.59x, durbin 0.73x vs integration; syrk +22% cycles at
-10% instructions (unexplained; being fixed). Reverted: bounds through
flat-cycle steps (ocaml-lu-decomp 0.33x but ocaml-nbody-imm 2.25x, linearrec
1.6x: an unmasked accumulator moves between integer and float registers).

Update (#2233 at 1d4901b2): syrk fixed by keeping every word-stride access
masked in a loop that writes (the unmasked strided miss-prone read beside a
row read-modify-write runs 1.2x the cycles; an `and` with an opaque all-ones
word restores it; mechanism in the core not identified). Costs syr2k's 0.79x.
39 changed programs: none slower beyond 2% after sweeps; correlation 0.31x,
covariance 0.32x, cholesky 0.42x, lu/ludcmp 0.50x, durbin 0.72x cycles. The lane
kernels run 1.30-1.44x the instructions in half the cycles (lane state stepped
through memory); kept, since the rule is about time. comp.ts +2,975.

Update (parallel): drafts #2253 (exit fix, 0ce9272b, on integration) and #2255
(lazy splits, 6938a7d6, on #2253). Splitting is limited to once per 20 µs per
thread (tree-bitonic at 10 threads was 1.85x: 3.3M splits of tiny frames; now
1,315 vs 1,292 ms). All 244 print expected at 1 and 10 threads; lane, poison
(117 forking tests), Metal (53 `!` tests) equal to integration. 10-thread wall
geomean: exit/integ 0.978, sp/exit 0.980. Costs: exit fix delaunay-animation
+6.8%, tree-bitonic +3.4% (10 threads); lazy splits at 1 thread osprey fib-par
+6.5%, atax +5.1%, pascal-par +4.3%, bicg +3.9%, seam-carve +5%, fork-every-level
micro +31%. Results: fork branch bench/par-split d54f9e48.

## 42. The drafts on the GPU (Metal, M4; 2026-11-24)

Results: nicolas-abril/bend-eqsat `results/gpu/` (9fab93d). GPU programs are
the 17 bend-runtime benches (79-99% of the run on the GPU), respelled/queens
r1-r3, pure_par_sum, and 54 runnable bang tests (little GPU work each). All
print the same at --gpu on and off on main, integration, trmc, closure,
observe, exit, split, array. GPU wall time: integration vs main hashmap 0.48
(#2135), lexer 0.68 (#2162, #2207), symreg 1.11 (#2153), queens r3 1.23 and r2
1.03 (#2177); trmc lexer 0.19 of integration (one destination frame instead
of a frame per character on the lane-strided device stack); observe queens
0.86, r3 0.91; closure, exit, split, array level (device code identical or
only dead additions).

symreg (#2153): not more work; Metal's lowering of the device `switch (fid)`
moves GPU time +-10% with the set of cases (adding six unreachable trivial
cases back restores it). Runtime issue: device dispatch order / two-level
switch, not fixed.

queens r3 (#2177): `segs_base` moves a call's frame push below the argument
setup for the host's call-site test (guarded `!DEVICE`), but the move also
applies on the device, so 9 argument and 5 frame values are live together.
Pushing at the old place on the device only: r3 1.962 -> 1.624 s (main 1.595),
r2 2.164 -> 2.078. Fix proposed (keep a device copy of the push under
`#if DEVICE`, the moved one as `if (!DEVICE && seq)`, same for the `//base`
frame-id store), not yet built.

tools/run.py --gpu on now builds the Metal lane on macOS (it built without
BEND_METAL before). The histogram-GPU cell builds and runs on this Mac.

## 43. GPU fix for #2177; integration includes the newer drafts (2026-11-24)

#2177 (`opt/call-site-returns` 4a9436ea): on the device a call's frame is
pushed at the call again (the moved push and the `//base` id store are
host-only); host C byte-identical after `unifdef -DDEVICE=0` on all tests and
244 programs. GPU: queens r3 1.993 -> 1.626 s, r2 0.96, runtime queens 0.95,
the rest level.

`opt/integration` 09d002f4 = main 3d5bf43d (#2288) + the earlier drafts + the
#2177 fix + #2227, #2228, #2233, #2253, #2255 (conflicts only #2255 x #2227 in
`emit_fork` and the segment/macro tables, kept both ways). Lane 1,123 tests no
status change; poison on 1,000 changed tests unchanged; 244 programs at 1 and
10 threads and the GPU programs and bang tests correct. No interaction
regression in instructions at 1 thread (all >3% items equal a single draft's
own cost: array-lanes' lane kernels, par-split's 1-thread cost, trmc on
ocaml-binarytrees5). perceus/deriv's emit needs ~5.4 GB (peak RSS) on the
combined branch (and on trmc, closure-elim): over the 4 GB default cap; it
prints expected at 5120 MB. Not in integration: #2223 and observe-general.

Device dispatch (symreg, #2153): GPU time flips +-10% with the number of
cases in the device switch (0-3 extra trivial cases slow, 4+ fast; the binary
gets smaller at the flip); two-level switch, one-segment-per-SIMD-group and
size optimisation keep the same pattern; no disassembler or counters
available for AGX here. Treat single-program GPU changes of a few percent as
within code-shape noise. No PR.

## 44. Bend vs Koru on the Osprey kernels: causes of the gap (2026-11-24)

Local (M4) board, koru e4198895, Bend opt/integration 09d002f4, hyperfine:
sequential Bend/Koru geomean 1.09 on the 16 sound kernels (1.24 on all 21);
parallel ports 1.03 on the 10 both have. Results and scripts:
~/Software/bend-opt-results/koru/ and koru-gap/{seq,par}/.

Parallel (gcdsum, nestedloop, coprime ~1.7-1.9x behind Koru-par): scheduling
and port grain only. The bend-par ports split depth 3 (8 leaves); main grows
to 2 rows, each grow thread runs a whole leaf depth-first before its 1 ms
deadline, the drain runs the other 6 on 6 threads: at most 6 of 10 busy, two
leaves deep (Bend at 4 threads = at 10). Koru: [parallel]for = 10 static chunks
on std.Thread.Pool, no stealing. Depth 7 ports: Bend beats Koru on gcdsum 12.1
vs 13.0, nestedloop 6.6 vs 7.2, coprime 11.0 vs 12.5; 1.05-1.29x on collatz,
digitsum, isqrt, primes. Runtime bound (skip grow, poll fk_poll every 4096
spin steps, newest frame splittable in a spin): gcdsum 23.7 -> 14.2; the
per-step counter costs 5-19% at 1 thread (needs a timer flag). Compiler
option: compile `go(n, i, acc)` with an associative acc as a halvable range.

Sequential: start-up +0.18 ms (per-lane allocator tables for 128 lanes, 8 GB
heap and 2 GB stack maps, 4 GB fork list, event pipe, printing via the IO
loop). ackermann 23.4 vs 17.3: one extra taken branch per return (ack_k1
jumps to ack, which tests m == 0 again); ack_k1 answering m == 0 itself gives
17.7 (widen #2177 to a continuation's tail call into its own def). Koru (and
Bend) beat C 6.5x/4.9x because deep native recursion overflows the return
predictor (2.5 ns/call past depth 64 vs 0.3 with an explicit stack).
digitsum: the accumulator's 2^48 test alone (testing at loop exit: 6.24 ->
4.71, C 4.52). collatz: the 3n+1 test keeps even/odd a branch (no tests 8.80,
acc test sunk 11.5; 3n+1 has no static bound). isqrt: the port computes the
Newton step twice and the Nat tests block clang's merge (both fixed 8.47 vs
Koru 8.73; range analysis, §24). textstats: String as a linked list, three
walks with mispredicted exits; fused walk 1.98, folding pure Base calls on
static literals 1.19 (Koru 1.40). exprtree: 30-step mulmod (native 2.99) and
Koru's arena (no allocation). factorial/powmod with a native 64-bit mulmod
26.2/20.6 ms (Koru 30.8/20.6); pascal respelled 24.7 (Koru 25.2).

## 45. Splitting big parallel leaves: polling vs deferring (2026-11-27)

Fork PR #35 (`opt/par-leaf`, closed): outermost leaf loops polled a global
"hunting" counter and split forks from inside the loop; the grow turn was
skipped when it would idle threads. 10-thread Osprey gains (gcdsum 24.0 ->
15.2 ms) but any cold path in a hot loop changes clang's code for the whole
loop: ocaml-nbody +14% at 1 thread, suffix-array +5%, dense-matmul +5% at 10
threads, bfs family +3-4.5% (grow skip). Loop versioning still cost nbody 14%
(the polled copy in the same function changes the plain one).

Fork PR #43 (`opt/par-defer` d3fbe48d, on integration 418a706e): in a grow turn
with fewer tasks than threads, a forking def's segment that reaches a leaf-loop
call after only matches and arithmetic hands back a task that reruns the same
segment in sequence (the loop keeps its single call site, so clang inlines it as
before; at most 4 leaves per thread per turn). 10 threads: gcdsum 25.6 -> 16.1,
nestedloop 13.3 -> 8.4, coprime 24.1 -> 15.8, collatz 0.72x, isqrt 0.77x; 1 and
2 threads level; parallel-ml geomean 0.999 (10 thr) / 1.000 (1 thr); no cycle
loss >5% anywhere. Rejected: deferring through a direct call to the loop (second
call site, nbody +14%, pure-msort +26%), lazy binary splitting (needs an
unprovable algebraic identity), heartbeat promotion (needs a check in the loop or
an allocating signal handler). Not covered: primes and mutual (the leaf call
follows another loop call).

## 46. Smaller Koru gaps: continuations, start-up, literal folding (2026-11-27)

Fork PRs on integration 418a706e (results ~/Software/bend-opt-results/small-gaps/):
- #45 `opt/cont-self-return` (+331 ttok): a tail call into a def with exactly
  one answering arm (<= 48 lines) runs that arm at the call (host only).
  ackermann -23.6% cycles (24.0 -> 18.4 ms vs Koru 18.3), tak -12.7% (par
  -16.4%), osprey pascal -7.6%; geomean -5.8% over 11 programs, none over +3%.
  Copying every answering arm lost (osprey fib +8.5%, respelled pascal +20%), so
  coins -15.8% and runtime queens -5.9% are given up. GPU queens r3 +2.8%.
- #46 `opt/lazy-startup` (+78 ttok): per-thread allocator rows, fork-list map
  at pool open, wake pipe with the first IO helper. ~20 us per run (empty
  program 1.094 -> 1.071 ms): a tenth of the 0.18 ms gap. The rest: larger
  binary (25-40 us before main) and teardown of large touched mappings
  (10-15 us each, mostly at exit).
- #47 `opt/literal-fold` (+2,782 ttok): a full call on closed arguments runs at
  compile time on the checker's evaluator (`term_wnf`; 65,536 unfoldings per
  call, values <= 64 nodes; no F32, functions, Arrays, IO; refused through
  @unsafe defs, whose Array copies alias). `score(word(k))` becomes a copy of
  `word` with scores in its arms (a table lookup). 510 sites in 155 programs;
  textstats 2.44 -> 1.31 ms (Koru 1.50); geomean -3.7% cycles over 43.
perceus/deriv's emit peaks at 5.29 GB on integration: over the 5 GB cap.

## 47. Nat range analysis (2026-11-27)

Fork PR #48 (`opt/nat-tests` 2b316e57, on integration 5a4a9f54; +8,360 ttok).
`nv_book`: a static interval analysis for Nat across defs (a parameter joins
every call's argument; a def used other than as a full call's head is open;
result intervals; rules per Base op, div/mod by zero defined; Nat match arms;
turn bounds from a parameter every self-call steps down, then sums bounded by
start + turns x step; Bool parameters passed as comparisons at every call
narrow inside a match; an add reading one variable on both sides is split at
its lowest value, which proves isqrt's y >= 1). The emitter drops the 2^48
test where the interval fits and emits plain / and % for divisors proven >= 1.
Limit-test sites in the 22 Osprey kernels 314 -> 136. 45 programs: 0.953x
cycles, 0.932x instructions; isqrt -40% (par -44%), digitsum -23%, nestedloop
-11%, collatz -7.5%; vs Koru isqrt 0.93x, digitsum 0.91x, nestedloop 0.83x,
collatz 1.06x. Loss: forked collatz +3.5% (sweep), from layout after two setup
multiplies lose their tests. Test sinking to loop exit (branch
`opt/nat-tests-sink`) reaches only collatz and loses there (forked +5.2%); not
in the PR.

## 48. Compile memory (2026-11-28)

opt/integration e99a7439 = 283a9041 + four fixes; all 244 emit under 4,096 MB
again, C byte-identical except kostya/json. Results:
~/Software/bend-opt-results/compile-mem/ (table-deriv-bisect.md, table-progs.md).
- Upstream: term-keyed memos (`ground` 5.5M entries, `uses`, `spines`, `opens`)
  kept every term a unit's emission built; c_units emits each unit 3-4 times and
  deriv's mul/powr/add elaborate to 0.5-2M-node bodies instantiated per literal
  bit. Live heap after c_units 2,122 MB on main (~1.08 GB dead). Fix: fork PR
  #50 `opt/compile-mem` a99025b8 (term/probe-valued memos -> WeakMaps; pure ones
  cleared when a unit starts with > 2^18 entries; arm_self's back(ps) chain built
  once per length). deriv: killed at 4 GB on 283a9041 -> 2.7-2.8 GB footprint
  (main 3.2 GB); one loaded run reached 3.47 GB.
- #40 hot-loops (59a9177b): nested HOT call sites multiplied (kostya/json 47M
  inlined lines, clang > 4 GB at -O0); `hot_cap` limits a segment's inlined size
  to 16,384 lines. json builds in 2.5 s / 212 MB; run +1.4% cycles vs before
  hot-loops; its runtime peak (893 MB) equals main's.
- #47 literal-fold (f94fdd61): a call also stops after 2^23 nodes of unfolded
  bodies (kmeans' U32.show(rbatch!(..)) ran the whole benchmark: 72M nodes).
- #43 par-defer (a9e7b8c1): leaf_defer collects a segment's called names once
  (boss_3d emit 1.33 GB -> 0.78 GB).
Bisect: the drafts mostly added garbage, not retained data (with the memo fix
live heap 1,038 -> 1,245 MB across all steps; literal-fold +160 MB retained).
Compile time: the 244 emit in 66 s + 14.5 s (deriv) vs 28 s + 6.3 s on main;
largest costs trmc's spin units (+4.8 s on deriv), borrowed-reads (+2.6 s), and
literal-fold's out-of-fuel calls (17 s across the 244).

## 49. Full measurement: opt/integration e99a7439 vs main 6180be5b (2026-11-30)

Report: ~/Software/bend-opt-results/full-2026-11-29/REPORT.md (programs.tsv);
nicolas-abril/bend-eqsat results/full-2026-11-29/ (9ec33fb). Local M4 data (the
cluster benchmark run was not done). All 244 correct on both builds (1 thread x5,
100 parallel ports at 10 threads x7); 20 GPU programs correct.
214 programs (30 set apart): 181 faster / 33 level / 0 slower after placement
sweeps (nbody, nussinov +35% at one placement, mutual: all level); cycles 0.690,
instructions 0.599, RSS 0.978. 10 threads (98 ports): wall 0.723 (parallel-ml
0.720, osprey par 0.801). One confirmed loss: osprey fib bend-par +5.7% at 10
threads, bisected to #2255 par-split (09d002f4) - likely the once-per-20-us
split throttle slowing an 11 ms fork tree's ramp-up; it is -19% at 1 thread.
Set apart: the 28 harness programs run 95-100% fewer cycles (#2180 `*_fix`),
rbtree-ck -65%, -unsafe -51%. Compile: emit 35 -> 78 s total (2.2x), cc 1.10x,
deriv's emit footprint 3,094 -> 2,588 MB. Koru (koruc b5e68b409): Bend seq vs
clang main 1.47x, integ 0.89x; the new koruc evaluates fib, hanoi, nestedloop and
pascal at compile time (~1 ms runs), so integ/Koru is 1.75x without the flawed
ports. GPU wall 0.868 (lexer 0.13, hashmap 0.47; symreg 1.10, the #2153 switch
effect). Cluster test gate: main 1872/1872; integ hangs on #43's three
fork_leaf_defer tests in the interpreter lane (too big), 1967/1967 without them.
Cluster run (47 M4 minis, 2026-11-30): all 244 correct; 214 programs cycles 0.693,
instructions 0.604, 10-thread wall 0.726 — same as local. Confirmed on quiet nodes:
osprey fib-par +7.8% at 10 threads (#2255); k-nucleotide +2.7% at 1 thread (sweep);
primes-par and respelled/mutual level. The whole 244 runs in ~2.5 min on the cluster
(tools/cluster.ts + node.py in the results dir).

## 50. fib-par at 10 threads: the cost of lazy-split notes (2026-11-30)

osprey fib bend-par was +7.8% at 10 threads on integration, bisected to #2255.
Not the 20 us throttle nor the 4-notes rule (each < 1%): every two-call fork
pushed a note (~9 instructions) and k2 dropped it (~8), on a program that forks
every ~38 instructions (553M -> 821M instructions at >= 2 threads); k2's
`seq & FK_SEQ` test cost ~15% cycles at 1 thread. The drain was balanced anyway.
Fix (fork PR #34, opt/par-split 3587c883; integration 68408f50): forks note only
while threads hunt or within FK_LEVELS = 8 levels of the stack base (16 MB-aligned
stacks: a mask of sp); a noted frame's id word is a per-fork d segment that drops
the note and jumps to k2 (an inlined answering arm drops it in place), so k2
tests nothing; the note is out of line, tests marked unlikely; split needs the
poller 16 words above the frame. fib-par 0.86-0.91x at 1-10 threads (10 threads
9.19 -> 8.03 ms, main 8.45); m-tiny 0.84-0.92x; everything else level (244 on the
cluster: 1-thread 0.997, 10-thread 0.999). Loss: ocaml-nbody-imm +7.4% at 10
threads (clang's code for two fork segments plus hunters crossing the 4096-step
sleep threshold); subset-sum +3% at 1 thread. Lessons: limiting notes by an
open-note count still noted 26% of forks; any per-fork taken branch costs fib
~30% at 2 threads; inlining the note path cost pascal 5% at 1 thread.

## 51. The 50x svg-render compile: closure-elim copy chains (2026-11-30)

check-convolve/morphology/text-paint-run (bend2-libs svg-render) emitted in
96-113 s on integration vs 2.4 s on main. Cause: #2228 closure-elim's only stop was
"a copy of k that passes k a new lambda stays a closure", checked against the def
being walked only. svg-render's `ppm.cols` and `packed.then` pass each other a new
lambda each step, so copies nested through the two defs one lambda deeper each
time until CLO_GROW (51 + 52 copies, captures to 53); each copy's body unfolds
the rest of the chain (~2,600 segments, 158K lines each, folded back by
segs_fuse): quadratic emission. A name-only lineage check still took 30 s (copies
of copies under new names). Fix (fork PR #31, opt/closure-elim 706f7c00;
integration 28908c49; +140 ttok): `clo_of` records each copy's source def and
the def it was made in; a copy is refused when a copy of the same source def up
its lineage has a key no longer than it. Emits 96-113 s -> 5.8-6.9 s; C identical
on 2,127 of the corpus; the five programs whose C changes are within 1% at run
time. Regression test tests/run/clo_elim_mutual.bend (0.2 s; 38-74 s before).

## 52. Compile-time cuts, byte-identical (2026-11-30)

opt/integration c750c128 (merges 3d0e67b5..c750c128 on 28908c49; +2,068 ttok).
C identical on the 2,129-program corpus; gate 1973/1973. Benchmarks emit 75.8 ->
64.1 s (main 33.7: 2.25x -> 1.90x); tar 1.29 -> 1.25 s (main 0.42), CardDemo 2.27 ->
2.15 (main 0.53), bendquest main 8.65 -> 8.60 (main 4.83), demos 5.35 -> 5.16 (main
2.59), deriv 15.1 -> 12.2. Cuts: literal-fold (#47 360a24dc) answers a repeated
failed closed call at once with the same fuel charge, and `cf_low` proves via Base's
unary Nat ops that closed literal sums/products/differences exceed the fuel
(cf_eval 14.2 -> 7.0 s); opt/compile-time 70568cd6 (lt_any) + 0a54062d (match-arm
work not redone per c_units round: mat_lits/arm_self walks kept, path_pos stops at
the first answer); trmc acc_def cheap checks first; closure-elim clo_size once per
body; hot-loops HOT size test once per callee; nat-tests relation rounds re-walk only
changed defs. Remaining on the owner's programs: genuine out-of-fuel folds (tar
huf_build/fixed_tables, CardDemo pow10, polybench run(0n), fib(35)) and
unfold-statements' fold_all/emit_deep/let_sink. Fuel cap measured, not applied:
2^13 -> benchmarks 65.6 -> 60.4 s, tar 1.4 -> 1.0 s, CardDemo 2.1 -> 1.9 s, C changes
in 12 programs, runtime within noise (unswept cycles within +-4.5%, instructions
within 0.2% except fasta +1.3% at 2^12).
Update: CF_FUEL = 2^13 (#47 a93d2dd1; integration 247f5c57). C changes in 12 of
the 269 timed programs (10 benchmarks, all level in 16-position sweeps; worst
wordfreq-par +4.3% 10-thread wall) and 353 of the 2,129 corpus (mostly Base tests;
outputs equal). Compile vs main: benchmarks 1.71x (was 2.25x before §52), tar
2.38x, CardDemo 3.48x, bendquest main 1.73x, demos 1.87x. Unfold-statements
(#2162) costs 28 s over 98 owner programs (CardDemo 0.9 -> 2.0 s, bend2-libs tests
78 -> 96 s): mostly successful unfolds (CardDemo ~15.7k per compile; fold_all walks
~14M nodes), repaid each c_units round; no exact cut found (fresh terms each round
defeat caching). Options left all change C: lower statement-unfold fuel, unfold
only after the other analyses settle, or only into defs whose matches constants
decide.

## 53. ocaml-nbody-imm after the note fix (2026-11-30)

+7.4% at 10 threads after #2255's 3587c883 had two causes: (1) the leaf loop
inlined into vss's fork segment got different registers and runs 9% slower on the
M4's E-cores only (45 -> 49 us per leaf; P-cores equal; reproduced by deleting the
dead note call alone; not alignment, position, stack or data layout); (2) the
slower E-core tails crossed fk_help's 4096-round sleep threshold (4096 empty rounds
take 25 us idle, ~170 us with 10 threads yielding), so hunters took 730-875 1 ms
sleeps per run. Fix (#34 a31ac97b; integration aeb20351; +307 ttok): the hunter's
spin is timed (io_tick every 64 rounds) and adapts per thread (25 us-1 ms in the alc
row's FK_SPIN slot; doubled when a drain ended within a spin of the sleep, halved
after long sleeps): 30-45 sleeps per run, nbody-imm 140.2 -> 136.5 ms (pre-3587c883
131.2). All 244 correct; 1-thread 0.999, 10-thread 1.002; scheduler set within
+-3.3%. Not fixed: the E-core register effect (nbody-imm ~+4%, subset-sum +3.5% at 1
thread); calling loops out of line from fork segments cost msort 27% (a select
became a branch) or ocaml-nbody 13% (F32 only).
Update (option 2): #2162 opt/unfold-statements f5f5cb1d, integration 09cb8b06: the
C lane runs statement unfolds off through the probe and first c_units round
(`FL.deep`), on from round 2 (the literal "after the facts settle" reading added
rounds: benchmarks +6.7%, tar +25%; round 2 gives the same C as it). Emit vs main:
CardDemo 3.53x -> 2.69x (1.81 -> 1.38 s), bendquest main 1.68x, bend2-libs tests
1.99x, benchmarks 1.71x, tar 2.23x. C changes in 436 of the 2,129 corpus (377 only
the static image); 152 changed benchmarks level (instructions 0.9999, cycles
0.996, 10-thread 0.997; sweeps level); lexer and symreg level; CardDemo and tar
level. Gate 1974/1974.

## 54. Leaf deferral for primes and mutual (2026-11-30)

#43 opt/par-defer 81e3937f + 3e25d4ad (integration 16dcd679; +330 ttok): the grow
defers BEFORE a straight run of `if (spin_X(...) == 0) return 0;` calls that
precede the leaf (instead of a purity rule or saving the call's result): the rerun
makes those calls once, so they need not be pure; a run with no call keeps the
deferral at the leaf (msort, skyline byte-identical). Only primes, mutual and 3 new
tests change C. 10 threads: primes 4.63 -> 4.21 ms (Koru-par 3.89), mutual 3.62 ->
3.49 (Koru 3.37); 244 level (0.9997 / 1.0009). Tests: fork_leaf_defer_{free,shared,
write}; the wrong version (deferral at the leaf, calls rerun) crashes _free and gives
a wrong sum in _write.

## 55. #45 with several answering arms (2026-11-30)

#45 opt/cont-self-return eccd4201 + 7c8d55b5 (integration 3aeb5428; +211 ttok).
Copying every answering arm lost for two reasons: (1) inside a continuation that
#2177 already copied into the callee, the tail jump is the callee's own back-edge,
so the copy saves nothing and lengthens clang's loop (coins' dive loop 9 -> 10
instructions, +25%); (2) in a real continuation segment clang lays the copied arms
as the fall-through, so a miss takes two taken branches before the callee repeats
the tests (hit rates: coins 99% win, queens 59% win, fib 38% and pascal 48% lose).
Rule: one answering arm keeps the old copy everywhere; several arms are copied only
outside continuations copied into the callee, not into a continuation a copied arm
also jumps to, and each test is marked unlikely (`__builtin_expect`). 12 programs
change: coins -19% cycles, parallel-ml fib -5% (10 threads -5.7%), runtime queens
-4%, respelled queens r1/r2 -2/-3%; worst +1.6%. Respelled pascal (its continuation
is jumped to directly by a copied arm) is excluded by structure; its loss with any
copy is not explained by counters.

## 56. E-core register parity; u64 block indexes (2026-11-30)

ocaml-nbody-imm's remaining +4% at 10 threads: M4 E-cores retire fewer register
writes per cycle when a loop's destinations cluster on one register parity (odd vs
even number); P-cores don't care. Renaming vss's leaf-loop temporary (the mov/bfi
pair building each field's u32 index) from w19 to any even register: 0.948 on
E-cores; a microbenchmark shows 12 same-parity adds 4.3 cycles/iteration vs 3.1
alternating. Any allocation change can flip it. Fix (#34 opt/par-split 3108eef5 +
58397c87; integration 8e737f36; +143 ttok): blk_ptr/blk_read/blk_write take a u64
index on the CPU (`BlkIx`; device keeps u32) - indexes stay below 2^31, so clang
folds the field offset into the load (one add per element instead of mov+bfi), and
the loop no longer depends on its registers. nbody-imm 10 threads 136.4 -> 127.8
ms (better than before the note fix, 131.2); E-pinned 1 thread 0.929; 244 level.
subset-sum's 1-thread +3.5% is a different, P-core codegen effect in pfor_go_1's
leaf arm (not the E-core one; clobbering caller-saved registers removes half); not
fixed. Gate notes: a shard command of ~8,065-8,120 bytes never starts (macOS ssh mux
`mm_send_fd: sendmsg: Message too long`); several minis lack /usr/local/bun.

## 57. Deforestation into integration (2026-12-01)

Fork PR #3 (opt/deforestation, from bendlang #2031) brought up to date and merged:
integration 00e1d5ae (+2,285 ttok). Fusion `c(p(xs), ys)` -> `c<p` built from
FL.cfh (closure-elim / literal-fold stored bodies) or the def's own body. Fixed two
bugs: a fused arm bound only live fields (erased fields shifted later ones; the
original draft too), and fusing a tail-recursive consumer over a producer whose
result forks serialised the forks (high-frag 1.32x at 10 threads) - now refused.
23 fused defs in 14 of the 244; closures/mapfold 0.28x cycles, respelled exprtree
0.72x, osprey exprtree 0.94x, tree-radix 0.93x; set apart: clbg binary-trees
0.39x, ocaml-binarytrees5 0.24x. Worst regex-redux +2.6%. CardDemo b250k 0.89x
(tranrept 0.80x), tar unchanged; emit time level. Tests lose some intermediate defs
to fusion (tmc_dest and ctor_tail_dest wrapped in identity defs to keep testing
TRMC; ~15 others not).

## 58. Automatic memoization (2026-12-01)

Fork PR #54 (opt/memo 521f7a1b + 0c525638; integration 13ce3ed0; +4,452 ttok).
Rule: a def that calls itself >= 2 times on one path, all parameters Nat/Bool/
fieldless enums, one-word result, not reaching or reached from a `!` call, table
<= 2^18 entries (shared pool <= 2^20, 8 MB, untouched pages free). Nat bounds from
nv_book (#48) on a probe book without the acc/#2180 rewrites; unbounded Nats get a
window over small values only if no self call raises that parameter or passes a
constant. The C-lane def becomes a wrapper (state miss/hit/outside; answer + 1 in
one aligned word, so racing threads store the same value; device ops always
"outside"; BEND_MEMO=off disables). 12 defs in 11 of the 244 (fib, coins, pascal,
tak and their par ports, respelled pascal, parallel-ml fib): 0.004-0.083x cycles,
collapsing to start-up; 233 programs byte-identical; owner programs unchanged (no
def recurses twice on words). Not covered: once-recursive defs (collatz, mutual,
gcd: would need a hash cache plus a loop copy), ackermann (rising argument).
Known loss outside the corpus: a deep linear two-call recursion with a computed flag
gets windowed (+46%). 16 existing tests' two-call defs now go through memo in the
C lane and no longer exercise the passes they were written for.

## 59. Representation by use: frozen nodes and 64-bit raw packing (2026-12-01)

Survey with run-time counters per constructor (~/Software/bend-opt-results/repr/):
the hot "built once, then only read" flow is interval-tree's CL (406M borrowed
reads, each through a count cell); n-body's 3.6x gap to C is copying 7-word
bodies through rev and accumulators (algorithmic; a ring allocator bound only
-0.6%); CardDemo's hot type is byte strings as List<&2,U32> (202M events),
read by owned matches - a byte-list-as-array representation would be the
candidate (not attempted). Built and merged (integration 347d475c):
- #55 opt/repr-frozen de5fbe66 (+381 ttok): a constructor of a shared type no
  match ever takes is frozen - its nodes have no per-field count cells, only the
  root is counted, reads peek, the last drop frees the whole structure.
  interval-tree -35.5% cycles (-30% at 10 threads); delaunay -1.1%.
- #56 opt/repr-pack64 0f6c55f2 (+592 ttok; extends #2218): two U32 fields share
  a 64-bit word where that drops the size class; raw words last, skipped by
  term_drop/term_fall and by shared takes and seals. 23 programs; interval-tree
  -15% more. Losses <= 2.7% (interval-tree-old: shared takes unpack).
Combined: 23 changed programs 0.969 cycles, 0.934 at 10 threads; owner programs
level. Left: per-instantiation freezing (List<Q> vs List<String>; nqueens -7%,
to-gif -11% bounds).

## 60. Every open fork draft into integration (2026-12-01)

integration f35b9a5d; gate 2021/2021 (real). Merged: #6 metal-dispatch-parts (GPU
tree-matmul -17%, symreg -13%, lexer -12%, tree-radix -9%; kmeans +6.7%,
histogram +5.6% from the split; devices of <= 16 segments keep one switch, fixing
queens +13%), #28 share-checked-ops (level), #29 drop-default-ctor (#2223;
rbtree-ck -62%, queens -2.5%, GPU queens -12%), #7 shared-borrow (ported onto the
lend variants; bfs-tree-entangled-fixed -23% cycles, -44% at 10 threads), #5
kind-reader and #4 adt-variance (checker; no C change), #36 wide-pin (level), #53
spec-unify tip with #49 funnel and #52 spec-const (palindrome -40%, lookup -17%,
fannkuch -6.5%). Skipped: #10 same-borrow (leaks 13,585 words on map_get_cursor on
its own base too; havlak +35%, cd +27%, pidigits +11%), #1 array-views (fannkuch
+6.7%, terrain GPU +9%, no gain), #51 (superseded by #53), #2 (superseded by
#31), #27 eqsat (superseded by #28/#29 and integration's binarytrees gains).
observe-general not merged (only exprtree over #29; deriv emit 5 -> 14 s, +1.6 GB).

## 61. Field-level reuse: n-body 3.32x -> 1.30x of C (2026-12-01)

Fork PR #58 (opt/field-update; integration e643c821; +1,903 ttok). Bound on
clbg n-body: the cost was stores of unchanged words (each a u32 truncation of the
loaded word, so clang keeps them); writing only changed words in reused cells
2.20G -> 1.53G cycles, and with step.fin building in the cell inter frees, 0.85G;
Two/St are already unboxed; cancelling the double rev gains nothing once rev writes
one word per node; the in-place outer loop would be the last 7% (not general).
Built: (1) ctr_build skips storing each word that is the local read from the reused
owned cell of the same constructor at the same position (not for taken/sealed
cells or reassigned locals; best-fit cell by kept words); (2) a call to a
non-looping native that allocates the class can take its caller's dying cell
(`spin_k_sN(..., r_sp, ...)`), when every later path would free it unused; (3) a
result word a native returns as its own parameter on every path becomes the
caller's argument local. n-body 2.198G -> 0.863G cycles (C 0.663G); finger-tree
0.92, -fip 0.94; 164 programs' C changes, geomean 0.988; worst rbtree-clrs +4.2%
(set apart; layout guess); owner programs level; compile time level. Poison found
two leaks in earlier versions (a handed cell never freed; a box kept after
term_keep), fixed.
