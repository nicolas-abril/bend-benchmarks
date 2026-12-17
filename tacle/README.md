# TACLeBench in Bend

Ports of TACLeBench (Falk et al., WCET 2016; https://github.com/tacle/tacle-bench
at c6a0d73e47, 2025-10-25; see `ORIGIN.md`): 57 programs from its 60, every
program of `bench/kernel/` (29), `bench/sequential/` but `epic` and `susan` (21 of
23), both of `bench/app/`, and of `bench/parallel/` DEBIE, two of ROSACE's five
thread programs, and both PapaBench programs (`autopilot`, `fly_by_wire`). What is not ported, and why, is listed below.

TACLeBench is a suite for worst-case execution time analysis: each program runs
once on a small fixed input (a few microseconds to a few milliseconds) and checks
its own result. Here each port runs its program RUNS times, a base count times the
number of command-line words (1 with no arguments, so no compiler sees a literal
count), varies the input per run so that no run can be hoisted out of the loop
(each section says how), and folds every run's result into a hash (`h = h * 31 +
value` or FNV-1a, 32-bit) that it prints with the run count. Every port has a C
driver, `reference/<program>/<program>_driver.c`: TACLeBench's program copied, with
each change marked `/* changed */` and a `main` that runs it RUNS times the same
way and prints what the port prints (and TACLeBench's own self-check, where it
still applies, on stderr). `expected.txt` is the driver's output at the port's
RUNS (`cc -O2`; the float drivers start with `#pragma STDC FP_CONTRACT OFF` so that
clang does not fuse multiply-adds, and the hashes match bit for bit).

Times: one M4 core (the cluster minis), the Bend program at `+RTS --threads 1 --gpu
off -RTS` built with `cc -std=c11 -O3`, median of 5, on bendlang/bend main
7b935ffd; the C driver built with `cc -O2`, at the same RUNS, the least of three
runs after the first (which pays macOS's first-launch check of a new binary).

| program | TACLeBench dir | core | runs (no arguments) | Bend, 1 thread | C driver |
|---|---|---|---:|---:|---:|
| `binarysearch` | `kernel/` | no | 320,000,000 | 0.98 s | 0.83 s |
| `bitcount` | `kernel/` | no | 2,300,000 | 1.01 s | 0.45 s |
| `bitonic` | `kernel/` | no | 2,000,000 | 0.93 s | 0.68 s |
| `bsort` | `kernel/` | no | 180,000 | 1.00 s | 0.33 s |
| `complex_updates` | `kernel/` | no | 16,000,000 | 0.86 s | 0.42 s |
| `cosf` | `kernel/` | yes | 2,000,000 | 0.89 s | 0.87 s |
| `countnegative` | `kernel/` | no | 3,200,000 | 1.00 s | 0.68 s |
| `cubic` | `kernel/` | no | 16,000 | 0.90 s | 0.76 s |
| `deg2rad` | `kernel/` | no | 3,600,000 | 1.09 s | 0.84 s |
| `fac` | `kernel/` | no | 70,000,000 | 1.20 s | 0.34 s |
| `fft` | `kernel/` | no | 60,000 | 0.92 s | 0.39 s |
| `filterbank` | `kernel/` | no | 3,000 | 0.84 s | 0.11 s |
| `fir2dim` | `kernel/` | no | 5,000,000 | 1.05 s | 0.09 s |
| `iir` | `kernel/` | no | 100,000,000 | 1.02 s | 2.60 s |
| `insertsort` | `kernel/` | no | 27,000,000 | 0.96 s | 0.74 s |
| `isqrt` | `kernel/` | no | 40,000 | 1.01 s | 1.20 s |
| `jfdctint` | `kernel/` | no | 4,500,000 | 0.98 s | 1.06 s |
| `lms` | `kernel/` | no | 180,000 | 0.90 s | 0.62 s |
| `ludcmp` | `kernel/` | no | 6,000,000 | 0.88 s | 0.50 s |
| `matrix1` | `kernel/` | no | 2,000,000 | 1.00 s | 0.42 s |
| `md5` | `kernel/` | no | 2,500 | 0.91 s | 0.62 s |
| `minver` | `kernel/` | no | 7,000,000 | 0.94 s | 0.37 s |
| `pm` | `kernel/` | no | 5,500 | 1.01 s | 0.62 s |
| `prime` | `kernel/` | no | 90,000,000 | 0.91 s | 0.62 s |
| `quicksort` | `kernel/` | no | 8,500 | 1.01 s | 0.70 s |
| `rad2deg` | `kernel/` | no | 3,600,000 | 0.84 s | 0.84 s |
| `recursion` | `kernel/` | no | 7,000,000 | 0.96 s | 0.64 s |
| `sha` | `kernel/` | no | 10,000 | 0.84 s | 0.62 s |
| `st` | `kernel/` | no | 110,000 | 0.91 s | 1.06 s |
| `adpcm_dec` | `sequential/` | no | 12,000,000 | 1.02 s | 0.43 s |
| `adpcm_enc` | `sequential/` | no | 7,000,000 | 1.04 s | 0.32 s |
| `ammunition` | `sequential/` | yes | 240 | 0.94 s | 0.63 s |
| `anagram` | `sequential/` | no | 12,000 | 0.95 s | 0.23 s |
| `audiobeam` | `sequential/` | no | 120,000 | 0.96 s | 0.64 s |
| `cjpeg_transupp` | `sequential/` | no | 11,000 | 0.90 s | 0.24 s |
| `cjpeg_wrbmp` | `sequential/` | no | 800,000 | 1.00 s | 5.67 s |
| `dijkstra` | `sequential/` | no | 130 | 1.14 s | 0.24 s |
| `fmref` | `sequential/` | no | 100,000 | 1.00 s | 0.59 s |
| `g723_enc` | `sequential/` | no | 48,000 | 1.04 s | 0.35 s |
| `gsm_dec` | `sequential/` | yes | 20,000 | 1.11 s | 1.16 s |
| `gsm_enc` | `sequential/` | no | 6,400 | 1.00 s | 0.57 s |
| `h264_dec` | `sequential/` | no | 2,400,000 | 0.99 s | 1.52 s |
| `huff_dec` | `sequential/` | yes | 48,000 | 0.97 s | 0.15 s |
| `huff_enc` | `sequential/` | yes | 32,000 | 0.91 s | 0.31 s |
| `mpeg2` | `sequential/` | yes | 140 | 0.94 s | 0.29 s |
| `ndes` | `sequential/` | no | 1,000,000 | 0.98 s | 1.18 s |
| `petrinet` | `sequential/` | no | 20,000,000 | 0.96 s | 0.61 s |
| `rijndael_dec` | `sequential/` | no | 7,000 | 0.99 s | 0.76 s |
| `rijndael_enc` | `sequential/` | yes | 7,500 | 1.01 s | 0.81 s |
| `statemate` | `sequential/` | yes | 2,000,000 | 1.06 s | 2.80 s |
| `lift` | `app/` | no | 40,000 | 0.92 s | 0.41 s |
| `powerwindow` | `app/` | yes | 9,000 | 0.94 s | 0.41 s |
| `debie` | `parallel/` | yes | 20 | 1.10 s | 0.05 s |
| `papabench/autopilot` | `parallel/` | no | 350,000 | 0.54 s (a) | 0.05 s |
| `papabench/fly_by_wire` | `parallel/` | no | 3,500,000 | 0.86 s | 0.24 s |
| `rosace/thread1` | `parallel/` | no | 4,096 | 0.63 s | 1.13 s |
| `rosace/thread2` | `parallel/` | no | 80 | 0.76 s | 0.35 s |

`debie` is based on the DEBIE-1 on-board software developed by Space Systems
Finland Ltd for Patria Aviation Oy (its terms of use ask every publication of
results obtained with it to say so; see `LICENSES/tacle-debie-terms`).

`core.txt` holds the programs whose kind of work the collection had no program
for; it says why the others are left out.

## Common to the ports

- Bend has `U32` and `F32` only. A C `int` (`short`, `signed char`) is a `U32` in
  two's complement: addition, subtraction, multiplication and bit operations are
  the same; comparisons, `>>`, `/`, `%` and conversions are small helpers
  (`I32.is_lt`, `I32.asr`, `I32.div`, ...), and stores into a `short` or `char`
  sign-extend or mask as the C's do. A `long` that only holds 32-bit values is a
  `U32`; where a program needs 64 bits (`adpcm_enc`'s filter accumulators) it
  has two `U32` limbs. Each section says which.
- Programs written in `double` (`lms`, `ludcmp`, `minver`, `rosace`,
  `papabench`, and the double constants and expressions of `fmref` and
  `audiobeam`) are ported in `F32`, and their drivers are the C in `float`, so
  their output is not the double program's. (`debie`'s and `quicksort`'s
  doubles hold values that `F32` holds exactly, so their drivers keep them.)
  The float programs that carry their own math library (TACLeBench's
  `wcclibm`, fdlibm's float functions: `cosf`, `cubic`, `fmref`, `audiobeam`,
  `rosace/thread2`, and Paparazzi's own sine, arctangent and square root in
  `papabench/autopilot`) have it ported in Bend, bit tests and all (`F32.bits`
  and its inverse), since it is part of the measured work.
- Global arrays are Bend `Array`s (a byte, char or short a `U32` slot), threaded
  through the code, often several C arrays in one `Array<U32>` at fixed offsets
  with C pointers as offsets; scalar globals and C structs are records. Tables
  and input data are decoded at startup (not in the timed loop's runs) from
  strings: one string literal of more than about 10,000 characters stops the
  bend2 checker ("the machine stack overflowed"), so long data is split over
  several.
- Loops are recursions; a `goto`, a `switch` that falls through or Duff's device
  is written as the equivalent loop or chain of calls and listed as a deviation.
  Code that TACLeBench's fixed configuration never reaches (volatile globals that
  are always the same) is left out where the section says so.

## Not ported

| program | TACLeBench dir | why |
|---|---|---|
| `epic` | `sequential/` | its licence (MIT, 1989) allows use, copying and modification "for educational and research purposes only"; "any other uses ... including but not limited to distribution in whole or in part" need M.I.T.'s and the authors' prior permission. Not copied. |
| `susan` | `sequential/` | its licence: "issued for research purposes only and remains the property of the UK Secretary of State for Defence ... must not be sold", and the algorithm is under UK patent 2272285. Not copied. |
| `rosace/thread3`, `thread4`, `thread5` | `parallel/rosace` | on their own (as TACLeBench runs each thread) they filter a buffer that only thread 2 writes: thread 3 and thread 5 output 0.0 on every call, thread 4 a value decaying from 230 into a buffer nothing reads, the same on every run whatever the input; their filter work is the one `thread1` and `thread2` already run. `reference/rosace/rosace_driver.c` runs them (`./a.out 3 RUNS`). |
| `cover` | `test/` | a test of WCET analysers, not a workload: three loops whose counter picks one of 120, 50 and 10 `switch` cases, to test path coverage. |
| `duff` | `test/` | a test of WCET analysers: Duff's device (a `switch` jumping into a `do`/`while`), which copies 43 bytes; Bend has no such control flow, and written as a loop it is a byte copy. |
| `test3` | `test/` | a test of WCET analysers (cache analysis): a 10 x 10 grid of generated functions, each calling its neighbours and touching parts of 8 arrays. |

## binarysearch

Binary search for a key among 15 (key, value) records (MRTC's `bs`, from the
SNU-RT Benchmark Suite for Worst Case Timing Analysis by Sung-Soo Lim): halve
`[low, up]` while `low <= up`, returning the value of the record whose key
matches, or -1. The records come from TACLeBench's generator
(`seed = (seed * 133 + 81) % 8095` from 0, a key then a value per record) and
are not sorted, as in the C. They are one `Array<U32>`, record `i`'s key at slot
`2i` and its value at `2i + 1` (the C's array of structs); keys and bounds are C
ints compared as signed.

Deviations:
- The records are made once; run k searches for `(8 + k) % 8095` (TACLeBench
  searches 8, which is not there), so some runs find their key.
- `(low + up) >> 1` is a logical shift: `low + up` is never negative there.
- The loop is a recursion with 16 steps of fuel (it runs at most 4 times).
- Every run's result is folded into a hash (`h = h * 31 + result`, 32-bit),
  printed with the run count. The driver checks TACLeBench's
  `binarysearch_return` on run 0 on stderr (0).
- `expected.txt` is `reference/binarysearch/binarysearch_driver.c`'s output at
  320000000 runs.

## bitcount

Eight ways of counting the set bits of a number (MiBench's `bitcount`, from Bob
Stout's and others' SNIPPETS), each run on 10 numbers, the counts summed into
`bitcount_n`: `x & (x - 1)` until zero (bitcnt_1.c), parallel adds of bit
fields (bitcnt_2.c), 8 nybble lookups and two orders of 4 byte lookups in a
256-entry table (bitcnt_3.c), recursive nybble and byte lookups while the rest
is nonzero (bitcnt_4.c), and shifting right while nonzero (bitcount.c). Method
`i` counts a Park-Miller random number (`bitcount_random`, Schrage's way) and
the 9 that follow it 13 apart; the generator is seeded with 1. The C picks the
method with a `switch` inside the inner loop (originally function pointers);
the port matches on the method's number there too. bitcnt_3.c and bitcnt_4.c
each have their own (identical) table; the port has two `Array<U32>`s (a `T`
record), made once from a string of 256 digits.

Deviations:
- The tables are made once; then the generator goes on from run to run (run 0
  is TACLeBench's), so every run counts other numbers.
- The C's `long`s hold values below 2^32 (the generator's are below 2^31, plus
  at most 9 * 13), so they are `U32`s; the byte views of `long` (the union in
  `bitcount_BW_btbl_bitcount`, the pointer in `bitcount_AR_btbl_bitcount` and
  `bitcount_btbl_bitcnt`) are its low bytes, as on a little-endian machine.
- The loops are recursions with fuel: 8 methods, 10 numbers, 32 steps for
  `x & (x - 1)`, 64 for the shifter (its `i < 64`).
- Every run's `bitcount_n` is folded into a hash (`h = h * 31 + n`, 32-bit),
  printed with the run count. The driver checks TACLeBench's `bitcount_return`
  on run 0 on stderr (0). The driver includes the four bitcnt files, renaming
  bitcnt_4.c's static table so the two stay apart in one file.
- `expected.txt` is `reference/bitcount/bitcount_driver.c`'s output at 2300000
  runs.

## bitonic

Bitonic sort of 32 ints (MiBench's, by Chris Leger): `bitonic_sort` sorts the
two halves of a range recursively in opposite directions, then `bitonic_merge`
compares-and-swaps each element of the first half with its partner `k` places
on (swapping when `dir == (a[i] > a[j])`) and merges both halves recursively.
TACLeBench sorts 32, 31, .., 1. The array is an `Array<U32>` holding the ints
in two's complement, compared as signed; the direction is a `Bool` (ASCENDING
is `True`).

Deviations:
- Run k sorts the input shifted by k (`32 + k, .., 1 + k`), so every run does
  the same swaps.
- `bitonic_merge`'s `for` loop is a recursion with 16 steps of fuel and the C's
  `i < lo + k` test.
- The sorted array of every run is folded into a hash (`h = h * 31 + value`,
  32-bit), printed with the run count. `bitonic_return`, shifted to
  `a[0] + a[21] + a[31] == 55 + 3k`, is checked on stderr by the driver (0 bad
  runs).
- `expected.txt` is `reference/bitonic/bitonic_driver.c`'s output at 2000000 runs.

## bsort

Bubble sort of 100 C ints (MRTC's `bsort100`): up to 99 passes, each comparing
neighbours and swapping them, breaking out of a pass once `Index > SIZE - i` and
out of the sort after a pass without a swap. TACLeBench sorts `-1, .., -100`
(reverse order, the worst case). The array is an `Array<U32>` holding the ints in
two's complement, compared as signed.

Deviations:
- Run k sorts the input shifted by k (`-1 - k, .., -100 - k`): still in reverse
  order, so every run does the same work.
- The sorted array of every run is folded into a hash (`h = h * 31 + value`,
  32-bit), printed with the run count. `bsort_return` (whether the array is sorted)
  is checked on stderr by the driver (0 unsorted runs).
- `expected.txt` is `reference/bsort/bsort_driver.c`'s output at 180000 runs.

## complex_updates

Sixteen complex updates `D(i) = C(i) + A(i) B(i)` in `float` (DSP-Stone's
`n_complex_updates_float`), real parts at even slots and imaginary parts at odd
ones, with the C's pointer walk and operation order: `Dr = Cr + Ar Br`, then
`Dr -= Ai Bi`; `Di = Ci + Ai Br`, then `Di += Ar Bi`, each `-=` and `+=` reading
D back. `complex_updates_init` pins the arrays down (A = 2 + 1j, B = 2 + 5j,
C = 3 + 4j, D = 0) and adds a volatile `x = 0` to the first 16 slots of each
(TACLeBench's own guard against constant propagation). The arrays are four
`Array<F32>`s (a `Q` record). The C is already in `float`, so the port is
exact, with no double-to-float change.

Deviations:
- Run k's `x` is `(k % 64) * 0.125` (TACLeBench: 0; run 0 is TACLeBench's), so
  no run is the same as the one before. The init is part of each run, as in
  TACLeBench.
- The loops are recursions with 16 steps of fuel each.
- D of every run is folded into a hash (`h = h * 31 + bits`, 32-bit, over the
  IEEE bits), printed with the run count. The driver checks TACLeBench's
  `complex_updates_return` on run 0 on stderr (0); it is built with
  `#pragma STDC FP_CONTRACT OFF`, so no FMA (the hashes match bit for bit).
- `expected.txt` is `reference/complex_updates/complex_updates_driver.c`'s
  output at 16000000 runs.

## cosf

Sums `cos(i)` for `i = 0, 0.1, .., 9.9` (stepped in float while `i < 10`)
with TACLeBench's own single-precision cosine, fdlibm's float code as
`wcclibm.c` carries it: `__cosf` reduces the argument by pi/2
(`__ieee754_rem_pio2f`: pi/2 in pieces, with a second or third round when
the first cancels, checked against a 32-entry table of multiples of pi/2), then evaluates
the sine or cosine polynomial (`__kernel_sinf`, `__kernel_cosf`) by the
quadrant. The library reads and writes float bits (`GET_FLOAT_WORD`,
`SET_FLOAT_WORD`); the port does it with `F32.bits` and `F32.of_bits`, and
does its integer tests on the bits with the C's signedness. The C is already
in `float` (TACLeBench replaced basicmath's doubles), so the port is exact.

Deviations:
- Run k adds `d = (k mod 1000) * 0.0001f` to every argument (`cos(i + d)`;
  the loop over i is the same; run 0 is TACLeBench's).
- Only the library functions cosf calls are ported (`__cosf`,
  `__ieee754_rem_pio2f`, `__kernel_cosf`, `__kernel_sinf`, `__fabsf`), every
  branch of them, constants as the C's literals. `__ieee754_rem_pio2f`'s
  `float *y` result is returned as a record `Rem{n, y0, y1}`; its table
  `npio2_hw` is an `Array<U32>` built once and threaded through the calls.
  `switch (n & 3)` is a chain of matches; each `if` is a match on a `Bool` in a
  helper def, and the C's conditional assignment (`qx` in `__kernel_cosf`) a
  `Bool.pick`.
- Each run's sum is folded into a hash (`h = h * 31 + bits`, 32-bit, over its
  IEEE bits), printed with the run count. The driver prints run 0's sum and
  `cosf_return` on stderr (`(int)` sum -4, 0). The driver is one translation
  unit (it includes `wcclibm.c`) built with `#pragma STDC FP_CONTRACT OFF`, so
  no FMA (the hashes match bit for bit).
- `expected.txt` is `reference/cosf/cosf_driver.c`'s output at 2000000 runs.

## countnegative

Sums and counts the non-negative and the negative entries of a 20 x 20 int
matrix (MRTC's `cnt`), in two nested loops, into four results (`Ptotal`,
`Pcnt`, `Ntotal`, `Ncnt`). TACLeBench's matrix comes from its generator
(`seed = (seed * 133 + 81) % 8095` from 0, row by row), so all its entries are
in 0 .. 8094. The matrix is an `Array<U32>` in row order (entry `(o, i)` at slot
`20 o + i`), the ints in two's complement; the results are a `Tot` record.

Deviations:
- TACLeBench's matrix is made once; run k first sets the matrix to it less
  `k % 8192` (a new function in the driver, `countnegative_shift`), so run 0
  sums TACLeBench's matrix and later runs have more and more negative entries,
  and both branches run. This copy is part of the timed work (400 reads,
  subtractions and writes a run, beside the sum's 400 reads).
- The loops are recursions with 20 steps of fuel each.
- The four results of every run are folded into a hash (`h = h * 31 + value`,
  32-bit), printed with the run count. The driver checks TACLeBench's
  `countnegative_return` on run 0 on stderr (0), and that every run counts 400
  entries (0 bad runs).
- `expected.txt` is `reference/countnegative/countnegative_driver.c`'s output at
  3200000 runs.

## cubic

Solves cubic equations `a x^3 + b x^2 + c x + d = 0` in float by Cardano's
method (MiBench basicmath's `SolveCubic`, public domain by Ross Cottrell):
with `Q`, `R` and `R^2 - Q^3 <= 0`, three real roots from `acos` and three
cosines; else one, from `pow(.., 1/3)`. One run solves TACLeBench's 4 fixed
equations and its 875-equation grid (`a = 1, 3, .., 9`, `b = 10, 8, .., 2`,
`c = 5, 6.5, .., 14`, `d = -1, -3, .., -9`, the loop variables stepped in
float as in the C). All the maths is TACLeBench's own single-precision
library, fdlibm's float code as `wcclibm.c` carries it: `__ieee754_acosf`,
`__ieee754_sqrtf` (the root bit by bit, 25 steps), `__cosf` (with
`__ieee754_rem_pio2f`, `__kernel_cosf`, `__kernel_sinf`), `__ieee754_powf`
(with `__fabsf`, `__isinff`, `__scalbnf`, `__copysignf`), every branch of
them, constants as the C's literals, float bits read and written with
`F32.bits` and `F32.of_bits` and tested with the C's signedness. The C is
already in `float` (TACLeBench replaced basicmath's doubles), so the port is
exact.

Deviations:
- Run k lowers the constant term d of every equation (the four fixed ones and
  the start of the d loop) by `e = (k mod 1000) * 0.001f`; the loops run the
  same counts. Run 0 is TACLeBench's; on other runs a few equations near a
  double root switch between one and three roots (the solution counts per run
  average 1046, TACLeBench's run has 1051).
- `cubic_x` (the roots; x[1] and x[2] keep their old values after a
  one-root solve, across runs too, as the C's global does) is a record
  `Xs{x0, x1, x2}`, threaded with the solution total, the hash and
  `__ieee754_rem_pio2f`'s table (an `Array<U32>` built once) in a state
  record. `__ieee754_rem_pio2f`'s `float *y` result is a record. `powf`'s
  two-entry tables `bp`, `dp_h`, `dp_l` are `Bool.pick`s on k (0 or 1).
  Each `if` that returns or branches is a match on a `Bool` in a helper def;
  conditional assignments are `Bool.pick`s; `switch (n & 3)` is a chain of
  matches.
- After every solve, the solution count and the three floats of `cubic_x`
  (their IEEE bits) are folded into a hash (`h = h * 31 + value`, 32-bit).
  The program prints the run count, the total of the solution counts (the
  sum of every run's `cubic_checksum`) and the hash. The driver prints run
  0's checksum and `cubic_return` on stderr (1051, 0). The driver is one
  translation unit (it includes `wcclibm.c`) built with
  `#pragma STDC FP_CONTRACT OFF`, so no FMA (the hashes match bit for bit).
- `expected.txt` is `reference/cubic/cubic_driver.c`'s output at 16000 runs.

## deg2rad

MiBench's `basicmath_small` conversion of degrees to radians: for `X` from 0
to 360 in steps of 1, stepped and tested in float (`X <= 360.0f`), sums
`X * PI / 180` with `PI = 3.14f` into `Y`. The C is already in `float`, so the
port is exact.

Deviations:
- Run k starts `X` at `-(k mod 64) / 64` (0 in run 0, as TACLeBench), so every
  run still takes 361 steps (the driver counts them) on different values.
- The loop is a `Nat`-fuel recursion matching on the `Bool` of the C's test.
- Each run's `Y` is folded into a hash (`h = h * 31 + bits`, 32-bit, over its
  IEEE bits), printed with the run count. The driver prints run 0's
  `deg2rad_return` on stderr (0) and the count of runs without 361 steps (0).
  The driver is built with `#pragma STDC FP_CONTRACT OFF`, so no FMA (the
  hashes match bit for bit).
- `expected.txt` is `reference/deg2rad/deg2rad_driver.c`'s output at 3600000 runs.

## fac

The sum of the factorials of 0 .. 5 (MRTC's `fac`), each computed by the
recursion `fac(n) = n * fac(n - 1)`, `fac(0) = 1`; the bound 5 is a volatile
in the C, a parameter in the port (with the C's `i <= fac_n` test). Values are
ints in two's complement in a `U32`.

Deviations:
- Run k's recursion ends in `fac(0) = 1 + k % 1024` (TACLeBench: 1; run 0 is
  TACLeBench's), a volatile `fac_base` in the driver, so its sum is
  `154 (1 + k % 1024)` and no run is the same as the one before; the inputs, so
  the calls, are TACLeBench's.
- The `for` loop is a recursion with 6 steps of fuel and the C's test.
- Every run's sum is folded into a hash (`h = h * 31 + sum`, 32-bit), printed
  with the run count. `fac_return`, scaled to `154 fac_base`, is checked on
  stderr by the driver (0 bad runs).
- `expected.txt` is `reference/fac/fac_driver.c`'s output at 70000000 runs.

## fft

A 1024-point radix-2 FFT on integers in 1.13 fixed point with unconditional
scaling (DSP-Stone's `fft_1024_13`, `fft_bit_reduct`): the bit-reversal
scramble of the 1024 complex samples, then 10 stages of butterflies (a complex
multiply by a twiddle factor from a 2046-entry table, `>> 13`, a complex add
and subtract), each stage followed by halving all 2048 values (`>> 1`).
`fft_init` converts TACLeBench's 1024 float samples to 1.13 (`fft_convert`,
with its own `exp2f` and `modff`) and interleaves them with zero imaginary
parts. The data and the twiddle table are `Array<U32>`s of C ints (compared
unsigned where the values are indices, shifted arithmetically where the C
shifts signed ints), the converted samples a third; the butterfly loops and
the scramble keep the C's loop structure and pointer offsets
(`p = data + j`, `q = data + i`, reading `*(p - 1)`, `*p`, `*(q - 1)`, `*q`).

Deviations:
- The float-to-1.13 conversion (`fft_float2fract`) runs once at startup; run k
  fills the data with the converted samples rotated by k (sample f is
  converted sample `(f + k) mod 1024`, `fft_pin_down`'s loop) and transforms
  it, so every run does the same work on different data. Run 0 is
  TACLeBench's.
- `fft_init`'s additions of a volatile 0 to the input and the twiddle table
  (TACLeBench's guard against constant propagation) are dropped; the rotation
  does that here.
- `fft_input.c`'s 1024 float samples are 64 copies of 16 values: the port
  lists the 16 and copies them. The 2046 twiddle factors are a `String` of
  the decimals, row by row as `fft_input.c` lists them, read into the array at
  startup.
- `fft_modff`'s test for a null `intpart` pointer is dropped (it is never
  null); `fft_convert`'s rounding (`rnd_val = -1; if (..) rnd_val = 0;`) is a
  `Bool.pick`; its `long`s hold 32-bit values and are `U32`.
- Loops with a fixed count (the scramble's 1024 steps, the 2048-value halving,
  the fill and the hash) are recursions with that much fuel; the others (the
  stage, twiddle and butterfly loops, the scramble's inner while) test the C's
  condition.
- All 2048 values of every run are folded into one hash (`h = h * 31 +
  value`, 32-bit), printed with the run count. The driver prints run 0's
  check sum and `fft_return` on stderr (3968, 0).
- `expected.txt` is `reference/fft/fft_driver.c`'s output at 60000 runs.

## filterbank

StreamIt's multirate filter bank over 256 float samples: for each of 8
branches, convolve the input `r` with the branch's 32-tap filter `H`
(`Vect_H[j] = sum of H[i][k] * r[j - k]` for `k < 32`, `k <= j`), downsample
by 8, upsample by 8 (zeros between), convolve with the branch's filter `F` and
add the result into the output `y`. `filterbank_main` builds
`r[i] = i + 1`, `H[j][i] = i * 32 + j * 8 + j + i + j + 1` and
`F[j][i] = i * j + j * j + j + i`, and runs the bank twice
(`filterbank_numiters = 2`). `r`, `y`, `H` and `F` (8 x 32, row by row) and
the branch's `Vect_H`, `Vect_Dn`, `Vect_Up`, `Vect_F` are `Array<F32>`s,
allocated once and handed from step to step in a record (`FB`); the C
allocates the branch arrays on the stack. The C is already in `float`, so the
port is exact.

Deviations:
- Run k builds `r[i] = i + 1 + (k mod 256)` (`i + 1` in run 0, as TACLeBench).
- The convolutions sum into a local and store `Vect_H[j]` (`Vect_F[j]`) once,
  where the C adds into the array slot (same additions in the same order).
  The tap loop tests `(k < 32) & ((j - k) >= 0)` each step, as the C does.
- Each run's 256 outputs are folded into a hash (`h = h * 31 + bits`,
  32-bit, over their IEEE bits), printed with the run count. The driver keeps
  `y` in a global for that, and counts on stderr the runs whose `(int)y[0]` is
  not `9408 * r[0]`, TACLeBench's check generalised (0). It is built with
  `#pragma STDC FP_CONTRACT OFF`, so no FMA (the hashes match bit for bit).
- `expected.txt` is `reference/filterbank/filterbank_driver.c`'s output at 3000 runs.

## fir2dim

DSPstone's `fir2dim_float`: a 3 x 3 FIR filter over a 4 x 4 image.
`fir2dim_main` pins its data down (`fir2dim_pin_down`: the image filled with
1, the 9 coefficients with 1, the image copied into a 6 x 6 array with a
border of zeros, the 16 outputs cleared), computes each output as the sum of
the coefficients times the 3 x 3 window of the array (three loops of three
taps, the coefficient pointer running on through all nine), sets
`fir2dim_result = (int)(out[0] + out[5] + array[9])`, and pins the data down
again. The image, coefficients, array and output are `Array<F32>`s, walked by
index as the C walks its pointers, in a record (`Fir`). The C is already in
`float`, so the port is exact.

Deviations:
- Run k fills the image with `v = 1 + (k mod 1024) / 1024` (1 in run 0, as
  TACLeBench) instead of 1.
- `fir2dim_pin_down` counts its loops with `register float` counters
  (`for (i = 0; i < 4; i++)` on floats); the port's loops are plain counted
  recursions. Each output is summed in a local and stored once, where the C
  adds into `*poutput` (same additions in the same order).
- `fir2dim_init`'s loops that XOR every byte of the arrays with a volatile 0
  (to keep compilers from folding the input) are left out; the varying image
  does that job.
- Each run's 16 outputs (before the second pin-down clears them) and its
  result are folded into a hash (`h = h * 31 + bits`, 32-bit, over the
  outputs' IEEE bits, then the result as an int), printed with the run count.
  The driver counts on stderr the runs whose result is not `(int)(14 * v)`,
  TACLeBench's check generalised (0). It is built with
  `#pragma STDC FP_CONTRACT OFF`, so no FMA (the hashes match bit for bit).
- `expected.txt` is `reference/fir2dim/fir2dim_driver.c`'s output at 5000000 runs.

## iir

DSPstone's `iir_N_sections_float`: one input sample through a cascade of 4
biquad IIR sections. Section f computes
`w = y - a1 * w(n-1) - a2 * w(n-2)` and `y = b0 * w + b1 * w(n-1) + b2 * w(n-2)`
from its 5 coefficients and 2 delay slots, then shifts its delay slots
(`w(n-2) = w(n-1)`, `w(n-1) = w`). `iir_init` sets the 20 coefficients to 7
and the 8 delay slots to 0, and the input to 1. The coefficients and delay
slots are `Array<F32>`s, indexed as the C walks its pointers (`5f .. 5f + 4`,
`2f`, `2f + 1`). The C is already in `float`, so the port is exact.

Deviations:
- A run is `iir_init` then `iir_main`; run k's input sample is
  `1 + (k mod 1024) / 1024` (1 in run 0, as TACLeBench).
- `iir_init`'s loops that XOR every byte of the arrays with a volatile 0 (to
  keep compilers from folding the input) are left out; the varying input
  does that job. The C's arrays are `volatile`, so it reloads `w(n-1)` for
  each use; the port reads each delay slot and coefficient once per section.
- Each run's 8 delay slots are folded into a hash (`h = h * 31 + bits`,
  32-bit, over their IEEE bits), printed with the run count. The driver counts
  on stderr the runs whose `iir_return` (the sum of the delay slots, as an int)
  is not `(int)(400 * x)`, TACLeBench's check generalised (0). It is built
  with `#pragma STDC FP_CONTRACT OFF`, so no FMA (the hashes match bit for
  bit).
- `expected.txt` is `reference/iir/iir_driver.c`'s output at 100000000 runs.

## insertsort

Insertion sort of 10 unsigned ints behind a 0 sentinel in slot 0 (MRTC's
`insertsort`, from the SNU-RT Benchmark Suite for Worst Case Timing Analysis by
Sung-Soo Lim): for `i` from 2 to 10, swap `a[j]` down while
`a[j] < a[j - 1]`. As insertsort.c does, it counts the outer iterations and
each inner loop's, keeping the least and the most (`iters_i`, `min_i`, `max_i`,
`iters_a`, `min_a`, `max_a`). TACLeBench sorts 0, 11, 10, .., 2 (reverse order,
the worst case: 45 swaps). The array is an `Array<U32>`; the counters are a
`Cnt` record.

Deviations:
- Run k sorts the input with all but the sentinel shifted by k
  (`0, 11 + k, .., 2 + k`): still in reverse order, so every run does the same
  work. The C copies the input from a local array into `insertsort_a`; the port
  writes it there directly.
- The `while` loops are recursions with fuel: 9 steps for the outer loop (its
  `i <= 10`), 10 for the inner one (the sentinel stops it after at most 9).
- The sorted array and the six counters of every run are folded into a hash
  (`h = h * 31 + value`, 32-bit), printed with the run count.
  `insertsort_return`, shifted to a sum of `65 + 10k`, is checked on stderr by
  the driver (0 bad runs).
- `expected.txt` is `reference/insertsort/insertsort_driver.c`'s output at
  27000000 runs.

## isqrt

Integer square roots, the base-2 long-hand way (MiBench basicmath's `usqrt`):
32 steps, each bringing the top two bits of x down into the remainder r and
trying one bit of the root a (`e = 2a + 1`; if `r >= e`, `r -= e` and `a++`),
with no multiply or divide; the root comes out times 2^16. `usqrt` copies a's
low four bytes into `struct int_sqrt` (two unsigned shorts) with
`basicmath_memcpy`, so on a little-endian machine `frac` gets the root's
integer part. `isqrt_main` roots 1 .. 1000 and 0x3fed0169 and sums the `frac`s
(53364). Values are `U32`, the 32-bit `unsigned long` of TACLeBench's targets.

Deviations:
- Run k roots 1 + k .. 1000 + k and 0x3fed0169 + k (TACLeBench's inputs
  shifted by k; run 0 is TACLeBench's). Every root is 32 steps, so the work is
  the same. All inputs stay below 2^30, so the driver's 64-bit `unsigned long`
  (arm64) gives what a 32-bit one does.
- `struct int_sqrt` is a record `IntSqrt{sqrt, frac}`; `basicmath_memcpy(q, &a,
  4)` is `memcpy(a)`, which builds the record from a's four bytes, low first
  (the C's byte copy on a little-endian target).
- The loops are recursions (32 and 1000 steps of fuel); the `if` is a match.
- Each run's checksum is folded into a hash (`h = h * 31 + checksum`, 32-bit),
  printed with the run count. The driver prints run 0's checksum and
  `isqrt_return` on stderr (53364, 0).
- `expected.txt` is `reference/isqrt/isqrt_driver.c`'s output at 40000 runs.

## jfdctint

The Independent JPEG Group's slow-but-accurate integer forward DCT
(`jpeg_fdct_islow`, Loeffler, Ligtenberg and Moschytz's method with 12
multiplies and 32 adds, constants in 13-bit fixed point) on one 8x8 block of
C ints, from the SNU-RT suite: pass 1 transforms each row in place (results
scaled up by 2 bits), pass 2 each column (descaled by 15 or 2 bits with
rounding). The block is an `Array<U32>` of 64 C ints in two's complement; each
row or column is read into eight values (`get8`, a chain of reads with the
array), transformed as the C does it, statement for statement, and written
back. `DESCALE` is an arithmetic shift with rounding; the `FIX_` constants
are written out.

Deviations:
- `jfdctint_init` fills the block from a generator (`seed = (seed * 133 + 81)
  % 65535`, from 1). Here, and in the driver, the generator's seed is kept
  between runs, so run k transforms its values 64k + 1 .. 64k + 64; run 0 is
  TACLeBench's block, and the driver checks it with `jfdctint_return` (its
  checksum) on stderr. The seeds stay in 0 .. 65534, so the port's unsigned
  `%` is the C's signed one.
- Every run's 64 outputs are folded into a hash (`h = h * 31 + value`,
  32-bit), printed with the run count. `expected.txt` is
  `reference/jfdctint/jfdctint_driver.c`'s output at 4500000 runs; the port
  prints it on bendlang main and opt/integration.

## lms

LMS adaptive signal enhancement (Jörg Mische's rewrite of `lms.c` from
Embree's "C Algorithms for Real-Time DSP"). `lms_init` builds 202 input
samples: a sine wave from a 6-entry table (`lms_sinus`) plus noise, from pairs
of LCG uniforms in the unit disc (drawn again while `v1 * v1 + v2 * v2 > 1`),
scaled by `1 / r`. `lms_main` runs a 21-tap adaptive filter from zero weights
and history over the first 201 samples, predicting each one's successor
(`lms_calc`: shift the history, update the power estimate
`sigma = alpha * x * x + (1 - alpha) * sigma`, filter, then move each weight
by `mu * (d - y) / sigma` times its history sample). The input, output,
weights, history and sine table are `Array<F32>`s; the filter's state is a
record (`St`).

Deviations:
- `lms_sintab`, `lms_sinus`, `lms_init`'s locals and `lms_return`'s sum are
  `double` in the C; the port and its driver use `float` (Bend has only
  `F32`), with float literals where they meet these. `lms_calc` and the
  arrays are `float` in the C already. `mu` is the C's `0.02 / (L + 1)`,
  a double rounded to the float parameter (the port writes its bits).
- `lms_init`'s seed is an `unsigned long` (64 bits); only its low 31 bits are
  read, which a 32-bit LCG gives the same, so the port's seed is a `U32`.
- `lms_init` runs once, before the runs (it builds the input). Run k runs
  `lms_main` on the input rotated by k mod 202 (TACLeBench's in run 0).
- Each run's 201 outputs are folded into a hash (`h = h * 31 + bits`, 32-bit,
  over their IEEE bits), printed with the run count. The driver prints run 0's
  `lms_return` on stderr (-42 in float; the C's expected 0 assumes double).
  It is built with `#pragma STDC FP_CONTRACT OFF`, so no FMA (the hashes
  match bit for bit).
- `expected.txt` is `reference/lms/lms_driver.c`'s output at 180000 runs.

## ludcmp

SNU-RT's (via MRTC) solution of simultaneous linear equations by LU
decomposition, for n = 5 (a 6 x 6 system): `ludcmp_init` builds
`A[i][j] = (i + 1) + (j + 1)`, ten times that on the diagonal, and `b[i]` the
row's sum; `ludcmp_test` decomposes A in place without pivoting (Doolittle,
column then row per step, giving up with 1 on a diagonal entry of magnitude
`<= eps = 1`), then solves `L y = b` and `U x = y`. A, b, x and y are
`Array<F32>`s, A row by row; a record (`LU`) carries the four.

Deviations:
- `double` in the C; the port and its driver use `float` (Bend has only
  `F32`).
- The C declares `a[50][50]`, `b[50]`, `x[50]`, `y[100]` and uses the
  6 x 6 corner; the port's A holds only that, rows 6 apart (64 slots), and
  b, x, y have 8 slots.
- `ludcmp_init`'s `volatile int x = 0`, added to every entry of A and b when
  nonzero (`if (x)`, to keep compilers from folding the input), is the float
  `(k mod 64) / 64` in run k (0 in run 0, as TACLeBench). The `if (i != 0)`
  around the first inner loop is dropped (the loop runs 0 times then).
- Each run's status and solution are folded into a hash (`h = h * 31 +
  value`, 32-bit, the solution as IEEE bits), printed with the run count. The
  driver prints run 0's `ludcmp_return` (0) and the count of failed solves (0)
  on stderr. It is built with `#pragma STDC FP_CONTRACT OFF`, so no FMA (the
  hashes match bit for bit).
- `expected.txt` is `reference/ludcmp/ludcmp_driver.c`'s output at 6000000 runs.

## matrix1

Matrix product `C = A B` of 10 x 10 ints (DSP-Stone's `matrix1`), with the C's
pointer walk: B and C are stored by columns; for each column `k` of C, `p_a`
goes back to the start of A, and for each row `i`, `p_b` goes to the start of
B's column `k`, C's entry is set to 0 and then `*p_c += *p_a++ * *p_b++` ten
times, in memory. `matrix1_pin_down` sets every entry of A and B to a volatile
`x = 1` and of C to 0. The matrices are three `Array<U32>`s (an `M` record),
the ints in two's complement; the pointers are indexes.

Deviations:
- Run k pins A and B down to `1 + k % 1024` (TACLeBench: 1; the bound keeps
  C's entries, `10 x^2`, from overflowing an int). The pin-down is part of each
  run, as in TACLeBench's init.
- The loops are recursions with 10 steps of fuel each (100 for the pin-down).
- C of every run is folded into a hash (`h = h * 31 + value`, 32-bit), printed
  with the run count. `matrix1_return`, scaled to a sum of
  `1000 (1 + k % 1024)^2`, is checked on stderr by the driver (0 bad runs).
- `expected.txt` is `reference/matrix1/matrix1_driver.c`'s output at 2000000
  runs.

## md5

Derived from the RSA Data Security, Inc. MD5 Message-Digest Algorithm.

The MD5 of Netbench's Diffie-Hellman application, driven by RSAREF's
random-structure seeding: `md5_main` seeds one random structure, then another
ten times (EXCHANGEKEYS); each seeding mixes the seed byte in 256 times, and each
mix is a full MD5 (`md5_orig_init`, `md5_update` with the one byte, `md5_final`:
padding, length, one `md5_transform`) whose 16-byte digest is added into the
structure's 128-bit state. That is 2,816 MD5 blocks a run. The context's state
(16 words, as TACLeBench has it), count and the transform's `x[16]` are
`Array<U32>`s of words; the buffer, digest, `bits`, `md5_PADDING`, the seed and
the random states are bytes, one per `U32` slot of an `Array<U32>`.

Deviations:
- `UINT4` is `unsigned long int` in md5.c; TACLeBench targets 32-bit machines,
  where that is 32 bits, so the driver makes it `unsigned int` (on a 64-bit host
  the rotations would be wrong). The port's words are `U32`s.
- Run k mixes in the seed byte k mod 256 (TACLeBench: always 0), so every run
  differs and does the same work.
- The arrays that are stack locals in the C (the `MD5_CTX` of each mix,
  `md5_transform`'s `x[16]`, `digest[64]`, `bits[8]`) are allocated once and
  passed along. `md5_memset` of the whole context zeroes its state, count and
  buffer slot by slot (the C: 136 bytes), with the same result.
- The FF/GG/HH/II macros are four defs; each step updates the first of its four
  words and the next step sees them rotated (a, b, c, d := d, a', b, c), which is
  what the C's argument order does. `count[1]`'s carry and `inputLen >> 29` are
  added in one write.
- `R_RANDOM_STRUCT`'s `output[16]` (never used) is left out.
- Every run's two random states (16 bytes each, in order) are folded into a hash
  (`h = h * 31 + byte`, 32-bit), printed with the run count; the driver checks
  `md5_return` (bytes still needed) on stderr: 0 bad runs.
- `expected.txt` is `reference/md5/md5_driver.c`'s output at 2500 runs; the
  port prints it on bendlang main and on opt/integration.

## minver

SNU-RT's (via MRTC) matrix inversion: `minver_minver` inverts a 3 x 3 matrix
in place by Gauss-Jordan elimination with partial pivoting (for each column,
the row with the largest magnitude is the pivot, the rows are swapped and the
permutation recorded, the pivot row is normalised and the column eliminated,
giving up on a pivot of magnitude `<= eps`), then undoes the permutation;
`minver_main` copies the matrix to `aa`, inverts it, copies the inverse to
`a_i` and multiplies it by `minver_b` with `minver_mmul`. The matrices are
`Array<F32>`s, rows 3 apart, and the permutation (`work`) an `Array<U32>`.
The C's quirks are kept: on a row swap the determinant becomes `-w` (the last
`|a[i][k]|` of the pivot search, not `-w1`), the unscrambling loop swaps
`a[k][i]` and `a[k][k]` once per column (three times), and `minver_b` is never
set, so the product is zero.

Deviations:
- `double` in the C; the port and its driver use `float` (Bend has only
  `F32`), with float literals.
- `minver_minver` overwrites `minver_a`, so each run starts from a fresh copy
  of its initial value (`minver_a0` in the driver, a table built once in the
  port). `minver_init`'s `volatile int x = 0`, added to every entry (to keep
  compilers from folding the input), is the float `(k mod 64) / 64` in run k
  (0 in run 0, as TACLeBench).
- The C's `work[500]` holds the 3 indexes used; the port's has 4 slots. The
  pivot search's `if (w > wmax)` is a `Bool.pick` of the new maximum and row.
- Each run's inverse, product and determinant are folded into a hash
  (`h = h * 31 + bits`, 32-bit, over their IEEE bits), printed with the run
  count. The driver prints run 0's `minver_return` on stderr: 1 in float (the
  inverse's entries sum to 0.47999987, which `(int)(sum * 100)` makes 47, not
  TACLeBench's 48, a double-precision expectation). It is built with
  `#pragma STDC FP_CONTRACT OFF`, so no FMA (the hashes match bit for bit).
- `expected.txt` is `reference/minver/minver_driver.c`'s output at 7000000 runs.

## pm

The HPEC Challenge pattern match kernel (Hector Chan, MIT Lincoln
Laboratory): which of 60 templates, 64-pixel profiles in dB, best matches a
test pattern. `pm_kernel` takes the test pattern's noise level (from its two
end pixels) and peak; pads it with noise on both sides for 21 range shifts
and, per shift, takes the mean of its pixels above twice the noise; then for
each template scales it to the test peak and moves it to the test noise
level (in the power domain, with pm's own `pow10f` and `log10f`, Taylor
series unrolled in pm_libm.c), marks its pixels above twice the noise, and
takes the MSE against each range shift; for the best shift it takes the MSE
of 21 magnitude scalings (-5 dB to 5 dB in 0.5 dB steps) and keeps the least;
the match is the template with the least score. Profiles and the arrays of
`pm_data_t` (`template_copy`, `all_shifted_test_db`, `MSE_scores`, ...) are
`Array<F32>`s, `template_exceed` an `Array<U32>` of flags, threaded through
the kernel in records; the kernel's constants (`test_noise_db`, ...) are a
record. The series keep the C's unrolled order of operations and its
constants (given by their float bits); everything is float, as in the C.

Deviations:
- `pm_kernel` overwrites the templates it works on, so every run first copies
  TACLeBench's templates into a working library (the driver does the same:
  `pm_init_lib` copies into `pm_lib_work`), rotated by the run number k:
  template t of run k is TACLeBench's template `(t + k) mod 60`. Each run
  does the same work; its scores come in another order and its match is
  `(12 - k) mod 60`.
- `pm_memcpy` and `pm_memset` copy floats and flags, not bytes; the series'
  coefficients are constants rather than reads from `pm_pow_coeff` and
  `pm_log_coeff`; only the test pattern's first row (the only one the kernel
  reads) is loaded; the `volatile` touches of the input pointers are not
  ported. `template_exceed_mean` is computed for every template (the C
  computes it only when some pixel exceeds, the only case that reads it).
- Every run's 60 `minimum_MSE_score`s (float bits) and its match index are
  folded into a hash, `h = h * 31 + value` (32-bit), printed with the run
  count. The driver checks on stderr that run 0 passes `pm_return` (match 12)
  and that every run k matches template `(12 - k) mod 60`.
- The driver is built with `#pragma STDC FP_CONTRACT OFF` (no fused
  multiply-adds, as Bend's C); the port's hash equals the driver's bit for
  bit. `expected.txt` is `reference/pm/pm_driver.c`'s output at 5500 runs; the
  port prints the same on bendlang main and opt/integration.

## prime

Trial-division primality test of two unsigned ints (MRTC's `prime`): `prime(n)`
is `n == 2` for even `n`, else it divides `n` by 3, 5, 7, .. while `i * i <= n`,
answering 0 at the first divisor and `n > 1` after the loop.
`prime_main` swaps the two numbers and computes `!(!prime(x) && !prime(y))`,
testing the second only if the first is not prime (the port keeps the
short circuit). The numbers come from TACLeBench's generator
(`seed = (seed * 133 + 81) % 8095`), seeded with 0: 81 and 2759.

Deviations:
- Run k seeds the generator with `k % 8095` (run 0 is TACLeBench's), so every
  run tests other numbers; the work varies from run to run (an even number
  costs one test, an odd one up to 44 divisions), and is the same on average
  over every 8095 runs.
- The loop is a recursion with 64 steps of fuel (it runs at most 44 times for
  numbers below 8095).
- Every run's result (0 or 1) is folded into a hash (`h = h * 31 + result`,
  32-bit), printed with the run count. The driver checks TACLeBench's
  `prime_return` on run 0 on stderr (0).
- `expected.txt` is `reference/prime/prime_driver.c`'s output at 90000000 runs.

## quicksort

MiBench's `qsort` as TACLeBench has it: its own quicksort (median of three
above 10 elements, a partition loop scanning from both ends, a recursive call
on one part and a loop on the other) in two copies, one sorting 681 words
(TACLeBench's text, up to 19 chars in 20-byte slots, by its `strcmp` reversed,
so in descending order) and one sorting 1000 3-D vectors of unsigned ints by
their distance from the origin. Elements are swapped by `quicksort_swapi`, a
byte at a time. Here the words are an `Array<U32>` of 681 x 20 slots, a char a
slot, swapped 20 slots at a time as the C swaps 20 bytes; the vectors are an
`Array<U32>` of 1000 x 4 slots (x, y, z and the distance's float bits),
swapped 4 slots at a time. The pivot, partition and recursion follow the C
step by step (pointers become slot indices); the two copies stay two copies.

Deviations:
- Run k sorts the input rotated by k: word `(i + k) mod 681` into slot `i`
  (copied as `quicksort_init` copies, up to its 0, then a 0 in slot 19) and
  vector `(i + k) mod 1000` into slot `i`; the copy is part of every run.
- `quicksort_init` computes each vector's distance with TACLeBench's own
  `powf` and `sqrtf` (fdlibm). That happens once, before the runs, in the
  driver and in the port. The port does not port fdlibm: for `y == 2` its
  `powf` returns `x * x`, and its bit-by-bit `sqrtf` rounds correctly, so
  the port computes `x * x` (x as a float) and `F32.sqrt`; the hashes match
  the driver, which uses TACLeBench's own functions.
- The distance is a `double` in the C struct holding a float result; the
  port keeps the float (exact), so a vector is 4 slots, not the struct's 24
  bytes.
- The constant-propagation border (`+=` of a `volatile` zero over the input)
  is not ported (the driver does it once).
- Every run's sorted output is folded into a hash, `h = h * 31 + value`
  (32-bit): each word's chars up to its 0, then each vector's x, y, z;
  printed with the run count. The driver checks on stderr that run 0 passes
  TACLeBench's own check and that every run came out sorted.
- `expected.txt` is `reference/quicksort/quicksort_driver.c`'s output at 8500
  runs; the port prints the same on bendlang main and opt/integration.

## rad2deg

MiBench's `basicmath_small` conversion of radians to degrees: for `X` from 0
while `X <= 2 * PI + 1e-6f`, stepping by `PI / 180` in float, sums
`X * 180 / PI` with `PI = 3.14f` into `Y` (360 steps). The C is already in
`float`, so the port is exact.

Deviations:
- Run k starts `X` at `(k mod 64) / 4096` (0 in run 0, as TACLeBench), well
  below a step, so every run still takes 360 steps (the driver counts them)
  on different values.
- The loop is a `Nat`-fuel recursion matching on the `Bool` of the C's test;
  the step and the bound (C constant expressions) are computed once in float
  and passed down.
- Each run's `Y` is folded into a hash (`h = h * 31 + bits`, 32-bit, over its
  IEEE bits), printed with the run count. The driver prints run 0's
  `rad2deg_return` on stderr (0) and the count of runs without 360 steps (0).
  The driver is built with `#pragma STDC FP_CONTRACT OFF`, so no FMA (the
  hashes match bit for bit).
- `expected.txt` is `reference/rad2deg/rad2deg_driver.c`'s output at 3600000 runs.

## recursion

The doubly recursive Fibonacci `fib(i) = fib(i - 1) + fib(i - 2)`,
`fib(0) = fib(1) = 1`, of 10 (MRTC's `recursion`): 177 calls, result 89. The
input 10 is a volatile in the C, a parameter in the port. Values are ints in
two's complement in a `U32`.

Deviations:
- Run k's recursion ends in `fib(0) = fib(1) = 1 + k % 1024` (TACLeBench: 1;
  run 0 is TACLeBench's), a global `recursion_base` in the driver, so its result
  is `89 (1 + k % 1024)` and no run is the same as the one before; the input,
  so the calls, are TACLeBench's.
- Every run's result is folded into a hash (`h = h * 31 + result`, 32-bit),
  printed with the run count. `recursion_return`, scaled to
  `89 recursion_base`, is checked on stderr by the driver (0 bad runs).
- `expected.txt` is `reference/recursion/recursion_driver.c`'s output at
  7000000 runs.

## sha

Peter C. Gutmann's NIST Secure Hash Algorithm (the 1993 SHA, with no rotation in
the message schedule), as modified by Uwe Hollerbach, over TACLeBench's
32,743-byte input (a text of 32,742 characters, then a 0 byte), as `sha_stream`
does it: `sha_fread` 8,192 bytes at a time into a buffer, `sha_update` copies each
64-byte block into `sha_info.data` with TACLeBench's copy of glibc's `memcpy`,
reverses each word's bytes and runs `sha_transform` (80-word schedule `W`, 4
rounds of 20 steps); `sha_final` pads, appends the bit count and transforms the
last block. 512 transforms a run. The input, the buffer and `sha_info.data` are
bytes, one per `U32` slot of an `Array<U32>` (the C's `data` is `LONG[16]`, which
`sha_transform` reads as words: the port joins 4 bytes, little-endian); the
digest and `W` are `Array<U32>`s of words.

TACLeBench's glibc `memcpy` is broken, and the port keeps it as it is: in
`sha_wordcopy_fwd_aligned` TACLeBench added a `break` to every case of the
unrolled loop's `switch` (glibc falls through), so each pass of the loop moves
one word; and its `WORD_COPY_FWD` macro has lost a brace, so after the word copy
the source pointer is not advanced and the tail bytes come from the start of the
source. A 64-byte block copy moves only words 0, 1 and 1 (to words 0, 7 and 15);
the rest of `sha_info.data` keeps what was there. The digest is not SHA's, but it
is what TACLeBench computes. The port has the word copy's two `switch`es as
arithmetic on the case number (documented in the code), and op_t loads and
stores as 4 byte slots.

Deviations:
- `LONG` and `op_t` are `unsigned long` in the C; TACLeBench targets 32-bit
  machines, where that is 32 bits, so the driver makes both `unsigned int` (on
  a 64-bit host `sha_byte_reverse` would swap 8-byte words, and the broken copy
  would take its "misaligned" branch, which copies nothing). The port's arrays
  are taken as word-aligned (the C's are).
- The driver is one file: sha.h, memhelper.h, memcpy.h, memset.h, memhelper.c,
  memcpy.c, memset.c, sha.c, with input_small.c included; the files' own
  `#include`s dropped and `printf`/`dprintf`/`atoi` declared by hand (sha.h's
  `size_t` typedef clashes with the system headers).
- Run k first adds 1 to input byte k mod 32743 (cumulatively), so every run's
  input differs and the work stays the same.
- `sha_glibc_memset` (correct: the driver was checked against a plain byte loop
  for every offset and length up to 64) is a byte loop; `sha_init` zeroes the 64
  bytes of `data` (the C: 16 words).
- `W[80]` and the 8,192-byte buffer are allocated once and passed along (C:
  stack locals).
- The input is loaded at startup from 32 string literals of 1,024 characters (a
  single 32,742-character literal overflowed the checker's stack).
- Every run's 5 digest words are folded into a hash (`h = h * 31 + word`,
  32-bit), printed with the run count; the driver checks `sha_return` (the bit
  count in `data[14] + data[15]`) on stderr: 0 bad runs.
- `expected.txt` is `reference/sha/sha_driver.c`'s output at 10000 runs; the
  port prints it on bendlang main and on opt/integration.

## st

MRTC's statistics program: fills two arrays of 1000 floats with
`i + random` (`seed = (seed * 133 + 81) % 8095`, continuing from the first
array into the second), computes each array's sum, mean, variance and
standard deviation, and their linear correlation coefficient, with st.c's own
square root (`st_sqrtf`: 19 Newton steps from `val / 10`, updating only until
`|val - x * x| <= 0.00001`). The arrays are `Array<F32>`s. The C is already in
`float`, so the port is exact.

Deviations:
- Run k starts the generator at `k mod 8095` (0 in run 0, as TACLeBench)
  and runs `st_init` and `st_main`.
- `st_calc_LinCorrCoef` computes `arrayA[i] - meanA` and `arrayB[i] - meanB`
  twice per element; the port computes each once (the same values).
- Each run's nine results (sums, means, variances, deviations, coefficient)
  are folded into a hash (`h = h * 31 + bits`, 32-bit, over their IEEE bits),
  printed with the run count. The driver prints run 0's `st_return` on
  stderr (0). It is built with `#pragma STDC FP_CONTRACT OFF`, so no FMA
  (the hashes match bit for bit).
- `expected.txt` is `reference/st/st_driver.c`'s output at 110000 runs.

## adpcm_dec

The CCITT G.722 sub-band ADPCM decoder of the SNU-RT Benchmark Suite (Sung-Soo
Lim, after P. M. Embree's "C Algorithms for Real-Time DSP"): each 8-bit code
is split into a 6-bit lower and a 2-bit higher sub-band code, each decoded by
its sub-band decoder (6-zero and 2-pole adaptive predictor, inverse quantizer,
`logscl`/`logsch` and `scalel` scale factor adaptation, `upzero`/`uppol1`/
`uppol2` coefficient updates), and the two reconstructed signals go through the
receive quadrature mirror filter (24 taps, accumulators `accumc`/`accumd`)
into two output samples. TACLeBench decodes 2 codes (`adpcm_dec_main`). The
C's global arrays (tables, delay lines, QMF accumulators, codes and output)
are one `Array<U32>` at fixed offsets, the C's pointer arguments offsets into
it; its decoder's scalar globals are two `Band` records (lower, higher), threaded
through. C ints are `U32`s in two's complement.

Deviations:
- Run k decodes `compressed[0] + k` and `compressed[1] + k / 256` (mod 256)
  of TACLeBench's codes `{0, 253, 32}` (so the runs cycle through all 65536
  pairs of codes), from a reset coder (`adpcm_dec_reset`). Each run starts at
  the minimum scale factor, so the samples are small (-1 .. 1), as
  TACLeBench's are (its check sums them to -2).
- C `long` (64-bit) holds values within 32 bits for every pair of codes
  (checked by instrumenting the C over all 65536): `U32` arithmetic.
- `adpcm_dec_init` also makes test data with the integer cosine of
  adpcm_enc, which the decoder never reads: left out of the port (the driver
  still runs `adpcm_dec_init` once). `adpcm_dec_il` is never assigned (0), so
  `dl` reads `qq6_code6_table[0]` every time, as in the C. `adpcm_dec_reset`
  also clears the encoder's `delay_dhx`/`delay_bph` (unused here): kept; the
  encoder scalars it resets are not represented.
- The C's scalar `?:` and if/else assignments are `Bool.pick`s (both arms
  computed; they are pure).
- Every run's 4 output samples (`adpcm_dec_result`) are folded into a hash
  (`h = h * 31 + sample`, 32-bit), printed with the run count. The driver
  prints run 0's `adpcm_dec_return` on stderr: 0. `expected.txt` is
  `reference/adpcm_dec/adpcm_dec_driver.c`'s output at 12000000 runs; the port
  prints it on bendlang main and opt/integration.

## adpcm_enc

The CCITT G.722 sub-band ADPCM encoder of the SNU-RT Benchmark Suite (Sung-Soo
Lim, after P. M. Embree's "C Algorithms for Real-Time DSP"): each pair of 16 kHz
samples goes through the transmit quadrature mirror filter (24 taps, `long
long` accumulators) into a lower and a higher sub-band signal, each coded by
its ADPCM encoder (6-zero and 2-pole adaptive predictor, `quantl`/in-line
`quanth` quantizer, `logscl`/`logsch` and `scalel` scale factor adaptation,
`upzero`/`uppol1`/`uppol2` coefficient updates) into one 8-bit code.
TACLeBench encodes 2 pairs (`adpcm_enc_main`) of the input `adpcm_enc_init`
makes with the program's own integer cosine. The C's global arrays (the
tables, the QMF delay line `tqmf`, the predictor delay lines and coefficients,
the input and the output) are one `Array<U32>` at fixed offsets, the C's
pointer arguments (`filtez`, `upzero`) offsets into it; its scalar globals
are two `Band` records (lower, higher sub-band), threaded through. C ints are
`U32`s in two's complement (signed compares, arithmetic shifts).

Deviations:
- Run k encodes TACLeBench's input plus k (each of the 6 samples), from a
  reset coder (`adpcm_enc_reset`, as `adpcm_enc_init` does before the one
  TACLeBench run). The input itself (`10 * cos(2000 * PI * i)`, i < 3, by
  `adpcm_enc_sin`, a Taylor series the C builds with `-fwrapv`) is made once
  at startup, in the port as in the driver: wrapping int arithmetic and
  truncating division. The series overflows, so the samples are near 2^31
  (1736745450, -701575096, -701575096, 0, 0, 0); only the first pair reaches
  the codes (the second enters the delay line after its products are taken).
- The QMF accumulators genuinely need 64 bits (products of those samples and
  the 24 coefficients): they are two `U32` limbs (`I64`: a signed 32x32->64
  product from 16-bit halves, add and subtract with carry, and the low 32 bits
  of `>> 15`, which is what the C's int assignment keeps). Every other `long
  long` in the program holds values within 32 bits on every run (checked by
  instrumenting the C over all 7,000,000 runs), so those are `U32` arithmetic.
- The tables the encoder never reads (`qq5_code5_table`, `qq6_code6_table`)
  are left out. `adpcm_enc_reset` clears `tqmf[0..22]` only, and `upzero`
  does not delay `dlti[2]`, as in the C.
- The C's scalar `?:` and if/else assignments are `Bool.pick`s (both arms
  computed; they are pure).
- Every run's two codes are folded into a hash (`h = h * 31 + code`, 32-bit),
  printed with the run count. The driver prints run 0's `adpcm_enc_return`
  (TACLeBench's checksum test) on stderr: 0. `expected.txt` is
  `reference/adpcm_enc/adpcm_enc_driver.c`'s output at 7000000 runs; the port
  prints it on bendlang main and opt/integration.

## ammunition

TACLeBench's test of two packages of Vladimir Makarov's AMMUNITION library
(from the DINO language): `bits`, bit strings at any bit offset in byte arrays
(test for zero, set, copy, move with overlap, compare), and `arithm`, integers
of any byte size, big-endian, two's complement, with an overflow bit (add,
subtract, multiply, divide by one digit or by Knuth's algorithm D, remainder,
shifts, and/or/not, the six comparisons, size changes, from and to decimal
strings), on top of TACLeBench's own `sprintf`, `atoi`, `strcmp`, `memcpy`,
`memmove`, `memset`, `memcmp`. The bits test runs 7 tests on two 8-byte strings;
the arithm test runs 35 tests on 4-byte numbers, eleven of which loop 4000
times (print i and a second operand with `sprintf`, read both with
`integer_from_string`, add / subtract / multiply / divide / take the remainder,
write the result with `integer_to_string`, check it with `atoi` or `strcmp`),
the others trying fixed cases (overflows, shifts, comparisons, size changes,
bit operations).

All of the C's byte arrays live at fixed offsets of one `Array<U32>` of 1024
slots, a byte a slot: the tests' buffers (`str`, `s`, `d`, `e`, `g`, the bits
test's `str`, `str1`), a region for each local byte array of the library
(`long_result`, the complement copies, `scaled_op1`, `normalized_op2`,
`extended_normalized_op2`, `temporary`, the `operand_copy`s; no function is
re-entered, so one region each is enough) and the string literals (written once
at startup, 16 slots each). A C pointer is an offset into that Array, so the
library's aliasing (results written over an operand, `memmove` and
`bit_string_move` within one string, `memmove`'s pointer comparisons) works as
in C. `ammunition_overflow_bit` is returned by every function that sets it; C
ints are `U32`s in two's complement, compared as signed where the C's can be
negative (bit lengths after subtraction, shift counts, `atoi`'s sign).

bend2 does not let a def destructure a pair it computed, and every Array read
returns one, so each def is cut after each such call into continuation defs
(`name.k1`, `name.k2`, ..) that take the pair and the def's live variables;
they were produced mechanically from a statement-by-statement draft.

Deviations:
- Run k (0, 1, ..) starts each of the eleven 4000-iteration loops of the
  arithm test at its i + k (`-2000 + k ..` or `k ..`), so the numbers and
  strings differ per run and the work stays the same; the bits tests and the
  fixed arithm cases are the same on every run.
- A hash (`h = h * 31 + v`, 32-bit) folds what the eleven loops check (the
  overflow bit, then `atoi`'s or `strcmp`'s result, as int bits), in order,
  and each run's `ammunition_result` (0 when every test passes); the program
  prints the run count and the hash. The driver checks the result on stderr
  (`bad runs: 0`).
- The C's `unsigned long long` and `long long` intermediates (`partial_sum`,
  the division by a digit, `to_based_string`'s division, Knuth's estimate,
  `sprintf_d`'s copy of the number) are `U32`s: their values stay below 2^24,
  and `sprintf_d` divides magnitudes as unsigned, which handles `INT_MIN` as
  the C's `long long` does.
- Loops that break or return early, and do-whiles, are recursions on a `Nat`
  fuel above their bound. The five C loops that look for a byte that is not
  0 (or not the sign fill) and set the overflow bit share one def (`scan`);
  `memmove`'s forward overlapping copy reuses `memcpy`'s loop (the same
  loop); the empty overflow-reaction functions are dropped.
- The C's short-circuits are kept where the right side does work
  (`string_to_unsigned_integer`'s `overflow || multiply(..)` and
  `|| add_digit(..)`, the tests' `overflow || strcmp(..)`, the bits package's
  `cond ? p[1] : 0` reads); where both sides are pure reads (`INTEGER_SIGN`)
  both are evaluated.
- Tests 12 to 35 (fixed cases) go through small helpers (`sh_case`,
  `cmp_case`, `bop_case`, `not_case`) that make the C's calls in the C's order
  (from_string, operation, to_string, check) for a signed or unsigned variant;
  the bits test's loops of `is_zero_bit_string` and `bit_string_comparison`
  checks take their length as `(a - i) / b + c` and `l - i`.
- TACLeBench's divisors are all below 256, so `divide_unsigned_integer`'s
  Knuth path is never taken (TACLeBench marks its loops `loopbound 0`); it is
  ported anyway and was checked separately against the C on 3000 divisions by
  divisors of 2 to 4 bytes (unsigned quotient, remainder, signed quotient:
  same bytes and overflow bits); that check is not part of the program.
- `expected.txt` is `reference/ammunition/ammunition_driver.c`'s output at 240
  runs; the port prints it with bendlang main and with opt/integration.

## anagram

Raymond Chen's anagram finder (1991), as TACLeBench has it: the anagrams of
three 11-character phrases ("todd austin", "john alledy", "mary updike")
among 2279 dictionary words. Per phrase: count its letters and pack each
letter's count into a bit field of a 32-bit `Quad`, each field with a sign
bit above it; walk the dictionary (preprocessed by `ReadDict` into entries
of size, letter count and word) and keep as candidates the words whose
letters fit the phrase, each with its own bit field; sort the 26 letters by
how often the candidates use them (anagram.c's own quicksort); then a depth-
first search that subtracts a candidate's field from the letters left (any
sign bit set: it does not fit), only goes down words holding the rarest
letter left and moves the others to the end of the list, and writes each
complete anagram into a buffer. The dictionary is an `Array<U32>` in
ReadDict's layout, a byte a slot; the phrase's letters are an `Array` of
`Letter` records (`anagram_Letter`), the candidates and the solution `Array`s
of `Cand` records (C: arrays of pointers to `anagram_Word` structs; `Word` is
taken by Base), the Quad pairs a record, the letter order and frequencies
`Array<U32>`s. Each run finds 13 anagrams.

Alterations (the licence asks for each to be indicated; the driver marks
each altered line):
- Run k walks the dictionary from word `k mod 2279` to its end, then from
  its first word up to word `k mod 2279` (the driver's `anagram_AddWords`
  keeps a copy of the loop for the second part, with each word's offset from
  a table filled once after `ReadDict`; the port has one walk with a flag for
  which part it is in). The candidates come in another order, so the search
  goes another way; every run writes 13 anagrams (156,000 in 12,000 runs).
- `anagram_DumpWords` also folds the buffer it writes (up to its 0) into a
  hash, `h = h * 31 + char` (32-bit), and counts the anagrams; the program
  prints the run count, the count and the hash. The driver checks on stderr
  that run 0 passes `anagram_return` ("duke yip arm").
- No simulated heap: `anagram_malloc`, `NewWord` and `NextWord` become
  writing a `Cand` record into slot `cpwCand` of the candidate array (the
  driver resets the simulated heap to just after the dictionary before each
  run, as 21000 bytes last for one run only). `ReadDict`'s first pass, which
  sizes the dictionary for `malloc`, and its `volatile` touch of each char
  are not ported; the dictionary is built once at startup.
- `anagram_qsort` sorts the int array `achByFrequency` swapping one slot per
  element (C: `anagram_swapi` over 4 bytes); the two unrolled steps of
  `anagram_OneStep` are two steps here too.
- `expected.txt` is `reference/anagram/anagram_driver.c`'s output at 12000
  runs; the port prints the same on bendlang main and opt/integration.

## audiobeam

Eugene Weinstein's delay-and-sum beamformer from StreamIt (MIT): 15
microphones in a line, a source at a fixed point. A run (`audiobeam_main`)
computes each microphone's distance to the source and its delay in samples
(342 m/s, 16 kHz), shifts the delays so the smallest is just above 1, takes
`max_delay` (the largest, rounded up: 14), splits each delay into floor, ceil
and fraction, and makes 15 Hamming weights. Then it reads TACLeBench's 384
lines of 15 samples (`audiobeaminput.c`) into a queue of `max_delay + 1`
rows, the first 13 lines to fill it, and for each later line sums every
microphone's sample interpolated between the queue rows around its delay,
times its weight, over 15: 371 beamformed samples. The math is the program's
own float libm (`audiobeamlibm.c`: fdlibm's bit-by-bit `sqrtf`, `cosf` with
its kernels and argument reduction, `floorf`, `ceilf`, `fabsf`), ported to
Bend as part of the measured work, on `F32.bits` and a `F32.of_bits`.

In Bend the input is an `Array<F32>` (5760 samples, decoded at startup from
strings of the floats' IEEE bits in hex, once, before the runs), the
microphone locations an `Array<F32>` of 45, the queue one `Array<F32>` with
row `r`, microphone `i` at slot `15 r + i` (C: `float **`, a row pointer per
slot), and `preprocessed_delays[15]` three arrays (`low`, `high`: `Array<U32>`
of C ints; `offset`: `Array<F32>`). The process loop's state (input position,
queue head) is a record threaded through it.

Deviations:
- Floats: audiobeam.c computes the Hamming weights in double (`audiobeam_M_PI`,
  0.54 and 0.46 are double constants); Bend has only `F32`, so the port and
  `reference/audiobeam/audiobeam_driver.c` use float constants there. The rest
  was float already. The driver is built without FMA contraction (`#pragma
  STDC FP_CONTRACT OFF`); the port's hash matches it bit for bit.
- Input: run k moves the source by `(k mod 1024) * 2^-22` along x (1.16770 ..
  1.16794), so every run's delays and samples differ while `max_delay` stays 14
  (the driver checks it on every run) and the work is the same.
- Memory: TACLeBench allocates from a simulated heap that is never freed; the
  driver resets it before each run, and the port keeps its arrays across runs
  (the delays, weights and results are fully rewritten each run) except the
  queue, which is a fresh zeroed `Array` each run (`audiobeam_init_data_queue`'s
  allocation and zeroing).
- Dropped as dead: `audiobeam_init`'s XOR of the data with a volatile zero
  (identity; the driver runs it once), `calculate_energy` (its window is -1, so
  it sums nothing, and the energy is never read), `time_index` and
  `queue->tail` in `process_signal` (written, never read), the
  `preprocessed_delays[i].delay` field (never read), the
  `weights != 0` and `beamform_results != 0` tests (always true:
  `hamming` is 1), `audiobeam_origin_location`. The one-beam loop
  (`num_beams` is 1) is one call. `process_signal`'s early `return -1` (input
  exhausted while filling the queue) is kept.
- `rem_pio2f`'s large-argument path (never reached) answers `n = 0` and the
  caller's zeros, as audiobeamlibm.c's does.
- Output: each run's 371 beamformed samples (IEEE bits) and its
  `audiobeam_checksum` (`(int)(sample[0] * 1000)`, from 0 each run) are folded
  into a hash, `h = h * 31 + value` (32-bit), printed with the run count. The
  driver reports on stderr how many runs had `audiobeam_return() != 0`
  (TACLeBench's own run gives 0, checksum -1): none at 120,000 runs.
- `expected.txt` is `reference/audiobeam/audiobeam_driver.c`'s output at 120,000 runs.

## cjpeg_transupp

The lossless transforms of jpegtran (IJG's `transupp.c`) as TACLeBench reduced
them: vertical flip, 90, 270 and 180 degree rotation and transverse
transposition of 8 x 8 blocks of DCT coefficients, each walking the blocks of
three components (the luma with TACLeBench's sampling factors 2 and 8, then
two chroma with 1 and 1),
for a 227 x 149 or 149 x 227 image. TACLeBench keeps one block of input per
transform (`cjpeg_transupp_input` .. `input5_2`, filled by its random
generator) and one output array each, so every block copies, transposes
(`dst[j*8+i] = src[i*8+j]`) and negates odd rows or columns from the same
input into the same output; the work is the loop nest and the per-block edge
checks. Every array is an `Array<U32>` holding a signed char as its byte
(0 .. 255); negation is mod 256, as the C's store into a signed char; the
checksum sums the bytes sign-extended. `src_ptr` and `dst_ptr` are indices; a
transform's arrays travel in a record with them.

Deviations:
- Run k seeds TACLeBench's random generator with k (`cjpeg_transupp_seed = k`,
  TACLeBench: 0) and fills the seven inputs from it, then runs the five
  transforms; the control flow does not depend on the data, so every run does
  the same work. Run 0 is TACLeBench's input; the driver checks its checksum
  against TACLeBench's 1624 on stderr.
- The C's comparisons of `int` and `unsigned` loop variables are U32
  comparisons (all the values are small and non-negative). Loops with a
  variable bound check it each iteration (fuel-bounded recursions); the
  fixed-count loops over a block's rows and columns (`DCTSIZE`) recurse that
  many times. The C's odd loops are kept: `for (i = 0; i < DCTSIZE; i++) j = 0;`
  before the edge-block loops (which then use `i = 8`), rot_180's `i` carried
  from the horizontally mirrored blocks into the right-edge copy loop
  (`do { ... i++; } while (i < DCTSIZE2)`, so one coefficient a block), the
  transverse's `dst_blk_x += h_samp_factor` inside the `offset_x` loop.
- `jpeg_compress_struct` is reduced to the five fields used (image width and
  height, maximum sampling factors, component count); the arrays' slots are
  rounded up to powers of two (Bend arrays); the transforms with one input get
  a one-slot unused array as their second source.
- Every run's `cjpeg_transupp_return` checksum is folded into a hash
  (`h = h * 31 + value`, 32-bit), then the five 512-byte outputs (as ints) after
  the last run; printed with the run count. `expected.txt` is
  `reference/cjpeg_transupp/cjpeg_transupp_driver.c`'s output at 11000 runs;
  the port prints it on bendlang main and opt/integration.

## cjpeg_wrbmp

The end of IJG's BMP writer (`wrbmp.c`) as TACLeBench drives it: twice (for a
2-component and a 3-component output, both with a 256-entry colormap)
`finish_output_bmp` walks the 30 output rows (TACLeBench's progress monitor
is a null pointer, so nothing is updated) and `write_colormap` writes the
colormap as 256 four-byte entries (blue, green, red, 0) and pads it with zero
entries up to 768, byte by byte through `putc_modified`, which stores the
byte, advances the stream pointer and adds the byte to a checksum. The
colormap (3 x 256 bytes, `input.c`'s) and the 6144-byte output buffer are
`Array<U32>`s of a byte a slot; the stream pointer is an index, kept with the
checksum in a state record; the decompress struct is a record of the four
fields used, the progress monitor a `Maybe` (always `None`).

Deviations:
- Run k builds the colormap as input.c's table plus k (mod 256, as the
  unsigned char stores it), then runs `cjpeg_wrbmp_main`; the work does not
  depend on the data. Run 0 is TACLeBench's input; the driver checks it with
  `cjpeg_wrbmp_return` on stderr. The table is decoded once at startup from a
  hex string (the C copies it from a volatile local array on every
  `initInput`).
- The RGB and grayscale colormap loops are the same code in the C; here one
  function serves both branches. The loops compare `i < num_colors` and
  `i < map_colors` as C ints on every iteration (fuel-bounded recursions).
- Every run's checksum is folded into a hash (`h = h * 31 + value`, 32-bit),
  then the 6144 output bytes after the last run; printed with the run count.
  `expected.txt` is `reference/cjpeg_wrbmp/cjpeg_wrbmp_driver.c`'s output at
  800000 runs (the driver includes input.c, changed as marked); the port
  prints it on bendlang main and opt/integration.

## dijkstra

Shortest paths over a 100-node graph given as an adjacency matrix of edge
costs 0..100 (MiBench's network `dijkstra`): 20 searches a run, from node `i`
to node `50 + i`. A search resets every node's distance and predecessor to
`NONE` (9999), queues the start node, then repeatedly dequeues the head and,
for each of its 100 neighbours whose path gets shorter, records the new
distance and enqueues the neighbour. The C's queue is a singly linked list of
items taken from a pool of 1000, and `dijkstra_enqueue` walks the whole list
from its head to append a new item, so a search with hundreds of enqueues
(up to 928) does a list step per queued item per enqueue: that walk is most
of the work. Here the queue is a `List` of
`Item{node, dist, prev}` records, appended to by recursion down the list (the
walked cells are rebuilt, where the C only links a new one), with the C's
item count and pool counter kept beside it; the matrix (`node * 100 + i`) and
the distance and predecessor tables are `Array<U32>`s, compared as C ints.

Deviations:
- Run k searches from node `(i + k) mod 100` to node `(50 + i + k) mod 100`
  (TACLeBench's pairs shifted by k); each run's work differs a little with
  its start nodes.
- The queue pool's `OUT_OF_MEMORY` path is kept (a failed enqueue ends the
  run's searches and adds -1 to its checksum) but never taken: the driver
  reports at most 928 of the 1000 items used over all runs.
- `dijkstra_init`'s touch of the matrix through a `volatile` zero is not
  ported (the driver does it once); the matrix is decoded once from a hex
  string at startup.
- Every run's checksum (TACLeBench's sum of the 20 distances) is folded into
  a hash, `h = h * 31 + checksum` (32-bit), printed with the run count. The
  driver checks on stderr that run 0's checksum is TACLeBench's 25.
- `expected.txt` is `reference/dijkstra/dijkstra_driver.c`'s output at 130
  runs; the port prints the same on bendlang main and opt/integration.

## fmref

The StreamIt FM radio reference in C (David Maze, MIT): a low-pass filter
(64 taps, cutoff 108 MHz at 250 MHz sampling, decimation 4), an FM demodulator
(`gain * atan(x[n] * x[n+1])`) and a 10-band equalizer (11 more 64-tap
low-pass filters, 55 Hz .. 1760 Hz, each band the difference of two
neighbouring filters' outputs times a gain), on four 200-float buffers with
read and write positions. A run (`fmref_main`) designs all 12 filters (each
tap `sin(w (i - 31.5)) / pi / (i - 31.5) * (0.54 - 0.46 cos(2 pi i / 63))`),
then runs the low-pass filter 67 times, the demodulator 66 times and the
equalizer twice on a ramp of input samples. The math is the program's own
float libm (`wcclibm.c`, fdlibm's `sinf`, `cosf`, `atanf`, `fabsf` and the
argument reduction `rem_pio2f` with its table), ported to Bend as part of the
measured work, on `F32.bits` and a `F32.of_bits` for the bit tests.

In Bend the buffers are a `FB` record (an `Array<F32>` of 256 slots holding
the 200 floats, `rpos`, `rlen`), each filter an `LPF` record (its taps as an
`Array<F32>`), and the equalizer's 11 filters and buffers (`LPFData lpf[11]`,
`FloatBuffer fb[11]`, walked in order) a `List` of `Band{lpf, fb}` next to
its gains; the globals (buffers, main filter, the libm tables
`fmref_npio2_hw`, `fmref_atanhi`, `fmref_atanlo`, the cutoffs) are one record
threaded through the run.

Deviations:
- Floats: fmref.c computes the filter taps and the demodulator gain in double
  (`M_PI` and `MAX_AMPLITUDE` are double constants); Bend has only `F32`, so the
  port and `reference/fmref/fmref_driver.c` use float constants and float
  arithmetic there. Everything else was float already. The driver is built
  without FMA contraction (`#pragma STDC FP_CONTRACT OFF`); the port's hash
  matches it bit for bit.
- Input: `fmref_get_floats` fills the buffer with `x, x + 1, ..` from a static
  `x` that starts at 0; run k starts it at k (the driver's `fmref_x`), so every
  run does the same work on different samples.
- `fmref_fb_compact` copies `rlen - rpos` *bytes* (a `char` loop), not floats,
  as fmref.c does: with 60 floats left it moves 15 and the low-pass filter
  then reads 45 stale samples. The port copies bytes the same way (byte `i` is
  byte `i % 4` of float `i / 4`, little-endian), so its samples match.
- `fmref_fb_ensure_writable`'s return value is never used and is dropped (its
  compaction is kept); the `fmref_numiters` loop is 2 steps every run (the C's
  static counter is reset by the driver).
- Constant table reads with constant indices (`fmref_aT[0]` .. `[10]`) are
  inlined as constants, as a C compiler does; the tables read at a computed
  index (`fmref_npio2_hw[n - 1]`, `fmref_atanhi[id]`, `fmref_atanlo[id]`) are
  `Array`s. `rem_pio2f`'s large-argument path (`|x| > 2^7 pi/2`, never reached
  here) returns `x - x` as wcclibm.c's does.
- Output: the values each run leaves in the low-pass, demodulator and
  equalizer buffers (67, 66 and 2 floats, from slot 0 to `rlen`) are folded
  into a hash, `h = h * 31 + IEEE bits` (32-bit), printed with the run count.
  fmref has no self-check (`fmref_return` is 0).
- `expected.txt` is `reference/fmref/fmref_driver.c`'s output at 100,000 runs.

## g723_enc

Sun Microsystems' G.723 (24 kbit/s) ADPCM encoder (`g72x.c`, `g723_24.c`,
`g711.c`): each of 256 A-law bytes is expanded to linear PCM
(`alaw2linear`), predicted by a 2-pole, 6-zero adaptive predictor whose
products are taken in a small floating-point format (`fmult`), and the
difference quantized in the log domain into a 3-bit code (`quantize`,
`reconstruct`); `update` adapts the step size (locked/unlocked, speed
control), the predictor coefficients (with tone/transition detection) and the
delay lines; the codes are packed into 96 output bytes (`pack_output`). The
C's arrays (the state's `a`, `b`, `pk`, `dq`, `sr`, the tables, `INPUT` and
`OUTPUT`) are one `Array<U32>` at fixed offsets; the state's scalars (`yl`,
`yu`, `dms`, `dml`, `ap`, `td`) a record `S`, `pack_output`'s statics a record
`P`, threaded through. C shorts and ints are `U32`s in two's complement,
every store into a short sign-extended from 16 bits as the C does.

Deviations:
- Run k encodes TACLeBench's 256 bytes rotated by k (sample i is
  `INPUT[(i + k) mod 256]`, written into `INPUT` before the run, as the driver
  does) from a fresh state (`g723_enc_init_state`). `pack_output`'s static
  `out_buffer`, `out_bits` and `i` are reset before each run (the driver makes
  them file-scope globals; without the reset `i` would run off `OUTPUT`).
- The encoder's switch on `in_coding` keeps only the A-law case (the only one
  `g723_enc_main` passes); `ulaw2linear` is not ported.
- TACLeBench's `quan` (0 when no entry is above the value, and `fmult` calling
  it with size 3) is ported as it is, its loop running `size` times.
- `long yl` holds values within 32 bits: a `U32`. In `update`, `a2p` is not
  set when the sample is treated as data (`tr`), where the C leaves it
  uninitialized and never reads it. The C's scalar `?:` and if/else
  assignments are `Bool.pick`s (both arms computed; they are pure); those that
  shift by a variable amount, or call `quan`, are `match`es.
- After every run the 256 entries of `OUTPUT` (96 written) are folded into a
  hash (`h = h * 31 + byte`, 32-bit), printed with the run count. The driver
  prints run 0's `g723_enc_return` (TACLeBench's checksum, 24284) on stderr:
  0. `expected.txt` is `reference/g723_enc/g723_enc_driver.c`'s output at 48000
  runs; the port prints it on bendlang main and opt/integration.

## gsm_dec

The GSM 06.10 full-rate (RPE-LTP, 13 kbit/s) speech decoder of Jutta Degener
and Carsten Bormann (TU Berlin), via MediaBench: TACLeBench decodes 20 frames
of 33 bytes (`gsm_dec_gsmdata`) into 20 x 160 samples (`gsm_dec_pcmdata`).
Each frame is unpacked into 8 log area ratios and, per 40-sample subframe, the
LTP lag and gain, the RPE grid position, block maximum and 13 pulses; the
pulses are inverse-quantized onto the grid (`RPE_Decoding`), the long-term
synthesis filter adds the lagged reconstructed residual (`dp0`, a 120-sample
history), the short-term synthesis lattice filter (8 reflection coefficients,
interpolated from the log area ratios over four segments) makes the signal,
and `Postprocessing` de-emphasizes and scales it, all in saturating 16-bit
fixed point (`add.h`). The C's arrays (the state's `dp0`, `LARpp` and `v`, the
tables `FAC` and `QLB`, the input and output buffers, and the decoder's local
arrays `LARc`, `Nc`, `Mc`, `bc`, `xmaxc`, `xmc`, `erp`, `wt`, `LARp`, `xMp`)
are one `Array<U32>` at fixed offsets; the state's scalars (`j`, `nrp`, `msr`)
a record `G`, threaded through. Words (short) and longs are `U32`s in two's
complement, every word store sign-extended from 16 bits; `GSM_ADD` is the
macro's "nonportable" unsigned range test, as in the C.

Deviations:
- Run k decodes frame `(i + k) mod 20` into output slot i, from a fresh
  decoder state (`gsm_dec_create`); the driver's `gsm_dec_main` does the same
  (through a new global `gsm_dec_k`). The output buffer carries over from run
  to run, in the driver too: TACLeBench's `Short_term_synthesis_filtering`
  loops `while (--k)`, so samples 12, 26, 39 and 159 of each frame are not
  written by the filter, and `Postprocessing` reads and rewrites the first
  three: they come from `gsm_dec_pcmdata`'s initial data on run 0 and from the
  previous run after it.
- `gsm_dec_create` zeroes the state byte by byte; the port zeroes `dp0`,
  `LARpp` and `v` and sets `nrp = 40` (the state's `z1`, `L_z2`, `mp` and `u`
  are not read by the decoder and are not represented).
- `RPE_grid_positioning`'s switch with fall-through cases (a rewritten Duff's
  device) is a loop writing `Mc` zeros, then `xMp[0]`; the do-while and the
  final while are kept. The `STEP` macro of the log-area-ratio decoding is
  eight calls, as unrolled; `Coefficients_40_159` is a copy loop. The frame
  unpacking is one statement per statement of the C (each a read, a shift
  and mask, and a store or an or-into-store). The magic-number check and the
  early stop of `gsm_dec_main` are kept (they never trigger).
- `longword` (64-bit `long`) values are products of two words and their sums,
  within 32 bits: `U32` arithmetic.
- `gsm_dec_pcmdata` (3200 words) and `gsm_dec_gsmdata` (660 bytes) are decoded
  at startup from hex strings (one string per frame of samples, one per four
  frames of bytes: a single 12800-character string overflowed the checker's
  stack).
- The C's scalar `?:` are `Bool.pick`s (both arms computed; they are pure);
  `gsm_dec_asl`/`gsm_dec_asr` are `match`es.
- After every run the whole output buffer (3200 samples) is folded into a
  hash (`h = h * 31 + sample`, 32-bit, samples as sign-extended ints), printed
  with the run count. The driver counts the runs `gsm_dec_return` flags on
  stderr: 0. `expected.txt` is `reference/gsm_dec/gsm_dec_driver.c`'s output
  at 20000 runs; the port prints it on bendlang main and opt/integration.

## gsm_enc

The GSM 06.10 full-rate (RPE-LTP) speech encoder of Jutta Degener and
Carsten Bormann (TU Berlin), as TACLeBench keeps it: 20 frames of 160 16-bit
samples, each encoded into 33 bytes. Per frame: preprocessing (downscaling,
offset compensation, preemphasis), LPC analysis (autocorrelation with dynamic
scaling, Schur recursion for 8 reflection coefficients, log area ratios and
their quantization), the short-term analysis filter (an 8-stage lattice with
interpolated coefficients), then four 40-sample sub-frames of long-term
prediction (the lag of the largest cross-correlation over 81 lags, the gain)
and RPE encoding (weighting filter, grid selection, APCM quantization and its
inverse, grid positioning), and the packing of the 76 parameters into the
frame's bytes. Shorts (`word`) are kept sign-extended in `U32`s and longs as
32 bits, both in two's complement; the GSM macros (`GSM_ADD`, `GSM_SUB`,
`GSM_MULT_R`, `GSM_L_ADD`, `GSM_ABS`, `SASR`, `saturate`) and
`gsm_enc_norm`, `_asl`, `_asr`, `_div` are functions on them, and every
assignment of an int to a short that can overflow truncates (`word`). The
C's arrays are `Array<U32>`s: the input samples, the output bytes, the
state's `dp0[280]`, `u[8]` and `LARpp[2][8]` (with its scalars `z1`, `L_z2`,
`mp`, `j`), the coder's static `e[50]`, the tables `bitoff`, `DLB`, `NRFAC`,
`FAC`, and each function's local arrays (`so`, `wt`, `x`, `xM`, `xMp`,
`L_ACF`, `ACF`, `P`, `K`, `LARp`), which are made (zeroed) where the C
declares them. They are threaded through the code in records.

Deviations:
- TACLeBench's `gsm_enc_Short_term_analysis_filtering` reads and writes `*s`
  without advancing `s` (its ChangeLog: "Fix memory corruption in
  gsm_enc_Short_term_analysis_filtering"), so each of the filter's four calls
  runs the lattice k_n times on the first sample of its part. The port does
  the same, so its output (and the C's) is not GSM's: it differs from the
  encoding stored in `data.h`'s `gsm_enc_gsmdata` from byte 6 on (549 of 660
  bytes). A port with the filter advancing `s` reproduces the stored
  encoding's first frame exactly (checked while porting).
- `gsm_enc_encode`'s six local parameter arrays (`LARc[8]`, `Nc[4]`, `bc[4]`,
  `Mc[4]`, `xmaxc[4]`, `xmc[52]`) are one array, at offsets 0, 8, 12, 16, 20
  and 24; the packing writes each of the 33 bytes as the C does, ORing the
  same masked and shifted fields. The functions that return a parameter
  through a pointer (`Nc_out`, `bc_out`, `Mc_out`, `xmaxc_out`, `exp_out`,
  `mant_out`) return it.
- Three `switch`es whose cases differ only in a constant are one loop with the
  constant picked by the switch: the autocorrelation's scaling (`16384 >>
  (scalauto - 1)`), the long-term filter's gain (`3277`, `11469`, `21299`,
  `32767` by `bc`). The grid positioning's `switch` falling through from case
  `Mc` (Mc zeros, then `xMp[0]`) is a loop of Mc zeros, then `xMp[0]`.
  `Coefficients_0_12`, `_13_26` and `_27_39` are one template over their
  formula. `gsm_enc_norm`'s nested `?:` computes both arms of each (selects).
- Run k encodes TACLeBench's 20 frames from a fresh state (`gsm_enc_init`,
  which zeroes it), starting at frame k % 20: frame i of run k is input frame
  (i + k) % 20; the driver does the same. Every run's 660 output bytes are
  folded into an FNV-1a hash, printed with the run count. `gsm_enc_return`
  always answers 0 (the driver prints it on stderr). The samples are decoded
  at startup from a hex string, `bitoff` from a digit string.
- `longword` is `long`, 64 bits on the M4; the port has 32 bits, as
  `private.h` intends ("32 bit signed int"). A driver built with `longword`
  as `int` prints the same hash (checked at 1000, 4000 and 6400 runs), so
  nothing here overflows 32 bits.
- `expected.txt` is `reference/gsm_enc/gsm_enc_driver.c`'s output at 6400
  runs; the port prints it on bendlang main and opt/integration.

## h264_dec

The chroma part of `decode_one_macroblock` of the H.264 reference decoder
(ldecode, via MediaBench II), as TACLeBench keeps it: for each of the two
chroma planes and 4 times (`b4`), for each of 4x4 pixels, read the motion
vector of the pixel's block from `mv_array` (65x65x2 signed chars), clip the
four reference positions around the vector's target into the 45x45 reference
plane (`list_imgUV`, 2x45x45 shorts), interpolate them bilinearly with the
vector's eighth-pel fraction into `img_mpr` (7x7 signed chars), then copy
`img_m7` (16x16 ints) into the decoded picture (2x64x54 signed chars). Every
C array is an `Array<U32>` (row-major, a value a slot, signed values
sign-extended); the arrays are a record threaded through the loops; the
`img_par` struct is a record of the seven fields the path reads, and the
decode's scale factors (`f1_x` .. `f4`, computed from it per decode) another.
Divisions, modulos and comparisons are C int ones; stores into char arrays
truncate to a signed char.

Deviations:
- The function's locals that are constants (`joff = ioff = 0`, `pred_dir =
  -1`, `mv_mode = 1`, `intra_prediction = curr_mb_field = smb =
  residue_transform_flag = 0`, `active_sps_chroma_format_idc = 1`,
  `max_y_cr = 287`) select one path through it, the one TACLeBench runs; only
  that path is ported (cc -O2 folds the others away too). The branch on
  `img->apply_weights` (a field, 0) is kept. `img`'s fields read only on the
  other paths (`mpr`, `direct_spatial_mv_pred_flag`, `type`,
  `chroma_log2_weight_denom`, `wp_round_chroma`) are left out.
- Run k decodes the macroblock at chroma position `(pix_c_x, pix_c_y) = (8 *
  (m % 44), 8 * ((m / 44) % 36))`, `m = k + 1440`, in the driver too (it sets
  the two fields before each run): the same work at another place of the
  picture, reading other motion vectors and reference pixels. Run 0 is
  TACLeBench's (256, 256), and the driver checks it with `h264_dec_return` on
  stderr. `h264_dec_init`'s XOR of every input byte with a volatile 0 is left
  out (it changes nothing); `mv_array` and `img_m7` are all zeros in
  `h264_decinput.c` and are made as zero arrays; `list_imgUV` is decoded at
  startup from a hex string.
- After every run `img_mpr[0..3][0..3]` (what the run interpolated, for plane
  1, as plane 0's is overwritten) is folded into a hash (`h = h * 31 +
  value`, 32-bit, values as ints), and the decoded picture after the last
  run; printed with the run count. `expected.txt` is
  `reference/h264_dec/h264_dec_driver.c`'s output at 2400000 runs (the driver
  includes h264_decinput.c); the port prints it on bendlang main and
  opt/integration.

## huff_enc

Counts the bytes of the text (plus an end mark, 256, of weight 1); makes a leaf
per byte that occurs; links the two lightest trees into an inner node until one
tree is left, sorting the list again after each link; reads each byte's code
(its path from the root, 1 for left) off the tree; writes a header (a bitmap
of the bytes that occur, each one's code length and its code), the text's
codes and the end mark's code, as bytes. The C does this on fixed arrays: a
heap of 514 nodes and a table of pointers into it that its own quicksort sorts
by weight; here leaves and inner nodes are `Tree` constructors, each with its
weight and the heap slot the C gives it (bytes 0..256 for leaves, 257 on for
inner nodes), in a `List` that a merge sort sorts. The sort's comparison reads
both trees' weight and slot, so it matches on each tree's tag, and the list
mixes the two kinds in no order. Codes and lengths are `Array`s (the C's code
table); the header and output go through a writer that packs bits into bytes.

Deviations:
- Equal weights: the C's quicksort is not stable and its comparison sees only
  weights, so which of two equal-weight trees it links first depends on its
  partition steps. The port and `reference/huff_enc/huff_enc_total.c` order
  equal weights by heap slot, greater first, a total order any sort agrees
  on. The codes, and so the bytes from the 36th on, differ from TACLeBench's
  (`huff_enc_total.c` says where on stderr); the work is the same.
- Run k (0, 1, ..) encodes the text rotated by k mod 600 characters, from a
  fresh writer: the same counts and tree on every run, so the tree's work is
  the same and the bit stream differs.
- The output is not kept: its bytes are folded into an FNV-1a hash and a
  count, which the program prints with the run count.
- `huff_enc.c`'s `main` returns whether its output matches a stored encoding
  (it does, 0); the port has no such check, its `expected.txt` is
  `huff_enc_total.c`'s output at the same run count.

## huff_dec

Reads the header (bitmap, lengths, codes) of TACLeBench's 419 encoded bytes;
builds the decoding tree by inserting each byte's code as a path from the
root (1 for left); then from the root, reads a bit, goes left or right, and on
a leaf writes its byte and goes back to the root, until the end mark's leaf.
The C allocates tree nodes from a fixed array of 514; here they are `Tree`
constructors (`Empty`, `Leaf{byte}`, `Node{left, right}`). The encoded bytes are
an `Array<U32>` (the C's input array), read through a reader that keeps the
C's bit buffer and its quirks (`huff_dec_read_code_1bit` and
`huff_dec_read_code_nbits` exactly). Each decode walks 3 to 10 nodes per byte
(39 symbols), and each step matches on a node whose kind the bits decide.

Deviations:
- Every run decodes the same bytes from a fresh reader; the output is folded
  into an FNV-1a hash and a count, printed with the run count.
- `huff_dec.c`'s `main` returns whether the output equals the text (it does,
  0); the port has no such check, its `expected.txt` is
  `reference/huff_dec/huff_dec_driver.c`'s output at the same run count
  (which checks, on stderr, that the first run equals the text).

## mpeg2

The motion estimation of the MPEG Software Simulation Group's MPEG-2 encoder
(`motion.c`), as TACLeBench configures it: a B frame picture (352 x 256,
`pict_struct` 3, `pict_type` 3, `frame_pred_dct` 0, M = 3) whose forward and
backward references and current picture are all TACLeBench's one frame. For
each of the 22 x 16 macroblocks: its variance; forward (window +-7) and
backward (+-3) `frame_estimate`, each a frame search and four field searches
(`fullsearch`: a full-pel search spiralling out from the centre, `dist1` sums
of absolute differences that stop once a row passes the best so far, then a
half-pel search of the 3 x 3 neighbours with interpolated blocks); the
interpolated distances (`bdist1`); the choice between the six predictions
(frame / field x forward / backward / interpolated), its squared error
(`dist2`, `bdist2`), intra or not; the motion vectors, types and variance
into the macroblock's info. The frame is an `Array<U32>` of a byte a slot and
the six frame pointers are indices into it; the 352 `mbinfo`s are five
Arrays (`mb_type`, `motion_type`, `MV[2][2][2]`, `mv_field_sel[2][2]`, `var`)
kept from run to run, as the C's global is.

Deviations:
- Only the configuration TACLeBench runs is ported: `mpeg2_field_ME`,
  `mpeg2_field_estimate`, `mpeg2_dpframe_estimate`, `mpeg2_dpfield_estimate`
  and `mpeg2_frame_ME`'s I, P and `frame_pred_dct` branches are not (TACLeBench
  selects them with volatile globals that are always 3, 3, 0 and M = 3, so they
  never run). The globals are constants; `frame_estimate`'s stores into
  `imins`/`jmins` (for dual prime, unused in a B picture) are left out.
- `dist1`'s row, which the C writes out pel by pel, is a 16-pel loop; the four
  interpolation cases of `dist1` and `dist2` (none, horizontal, vertical,
  both) are one row loop instantiated by Bend templates (`~ip` the
  interpolation, `~op` the accumulation: `if ((v = ..) < 0) v = -v; s += v`,
  `if (v >= 0) s += v; else s -= v`, `s += v * v`), one specialised copy per
  case as in the C; `bdist1`/`bdist2` share a template the same way. Only the
  uninterpolated `dist1` breaks early, as in the C.
- Run k first XORs every byte of the frame with k mod 256 (`mpeg2_init`'s
  bitmask, TACLeBench's a volatile 0), in place, so run k's frame is the
  original XOR (0 ^ 1 ^ .. ^ k) mod 256; the searches' early exits depend on
  the data, so the work varies a little from run to run. Run 0 is TACLeBench's
  input; the driver checks its checksum against TACLeBench's -116 on stderr.
- The frame (90112 bytes) is decoded at startup from 44 hex strings of 2048
  bytes (one 180,224-character literal stops the bend2 checker with "the
  machine stack overflowed (a deep recursion, or a literal too large to
  expand)").
- Every run's `mpeg2_return` checksum (the sum of all motion vectors) is
  folded into a hash (`h = h * 31 + value`, 32-bit), then every macroblock's
  `mb_type`, `motion_type` and `var` after the last run; printed with the run
  count. `expected.txt` is `reference/mpeg2/mpeg2_driver.c`'s output at 140
  runs; the port prints it on bendlang main and opt/integration.

## ndes

A DES (MRTC's `ndes`), bit by bit: `ndes_des` with a fresh key schedule
(`newkey = 1`) in decryption order (`isw = 1`): the key permuted through `ipc1`
into `icd`, the 16 subkeys built through `ipc2` (`ndes_ks`, rotating `icd`), the
input permuted through `ip`, 16 rounds of `ndes_cyfun` (expansion through `iet`,
the S-boxes `is` and `ibin`, and the final permutation), and the output through
`ipm`. Every bit goes through `ndes_getbit`, a lookup in `ndes_bit`. ndes.c's
`ndes_cyfun` ends its last loop with `j = 0` and reads `ipp[0]`, so it always
yields 0 and the cipher reduces to permutations; that is kept as it is (the
work is all done). The constant tables are one `Array<U32>` (`ndes_bit` at 0,
`ipc1` 64, `ipc2` 128, `ip` 192, `ipm` 320, `iet` 448, `ipp` 512, `ibin` 576,
`is` 1024, row-major); the 16 subkeys `kns` are an `Array<U32>` of 3 words each,
`ndes_cyfun`'s `iec` an `Array<U32>`, `icd` two `U32`s.

Deviations:
- Run k encrypts the input (35 + k, 26 + k) (TACLeBench: (35, 26)) under
  TACLeBench's key (2, 16), so `ndes_return` (which checks `icd`) still holds:
  the driver reports 0 bad runs.
- `ndes_init`'s table copies and `ndes_des`'s `initflag` block (`ndes_bit`) are
  done once, as in the C (the driver calls `ndes_init` once and sets the per-run
  fields itself). `ibin`, a `volatile` local that the C fills on every call of
  `ndes_cyfun`, is built once with the other tables.
- The three permutation loops of `ndes_des` (key through `ipc1`, input through
  `ip`, output through `ipm`) are one def taking the table's offset; the C's
  copy `pg = kns[i]` before `ndes_ks` overwrites it is left out.
- ndes.c's `unsigned long`s hold 32-bit values only, so the driver keeps them;
  the port uses `U32`.
- Every run's output (`l`, then `r`) is folded into a hash (`h = h * 31 + word`,
  32-bit), printed with the run count.
- `expected.txt` is `reference/ndes/ndes_driver.c`'s output at 1000000 runs; the
  port prints it on bendlang main and on opt/integration.

## petrinet

Friedhelm Stappert's simulation of an extended Petri net (generated code from
the Malardalen WCET benchmarks, more than 250 if-statements): places P1 (3
tokens), P2 (5) and P3 (6 slots), and two rounds of 30 guarded transitions:
T1 in each of the 6 orders of P1's tokens (fires when the last two are equal
and the first is smaller: P1's tokens go, x, y and x - y go to P3) and T2 in
24 orders of P2's tokens (fires when the last three are equal and the second
is larger: 4 tokens go, a, b and a + b go to P3), each guarded first by the
markings (P1 has 3, P2 has 4, P3 has room for 3). Each place's token values
are an `Array<U32>` (the C's `volatile long` arrays: the values are small, so
32-bit two's complement, compared as signed), the three markings ride beside
the arrays in a record `Net`. The generated if-blocks are one def chain per
transition (`t1`, `t2`) called with the block's token order, in the C's order.

Deviations:
- TACLeBench leaves the token values at 0 (uninitialised globals), so nothing
  ever fires. Run k fills P1's 3 and P2's 5 values with bits of
  k * 2654435761 (value i is bits 16 + 2i and 17 + 2i, minus 1: -1 .. 2) and
  clears P3; the markings start at 3, 5 and 0 as in `petrinet_init`. About a
  third of the runs fire a transition (the driver prints how many on stderr).
- `long` is 64-bit in the C; the port uses U32 (every value fits in -4 .. 4).
- A T2 block reads the three token values of its equality guard (`P2[b] ==
  P2[c] && P2[b] == P2[d]`) together, where the C's `&&` skips the second
  comparison when the first fails; no value or branch outcome changes.
- Every run's TACLe checksum (`petrinet_return`'s sum of all token values,
  which TACLe compares with 0) and the three markings are folded into a hash
  (`h = h * 31 + x`, 32-bit), printed with the run count.
- `expected.txt` is `reference/petrinet/petrinet_driver.c`'s output at
  20,000,000 runs.

## rijndael_dec

AES-256 decryption in CBC mode (Brian Gladman's Rijndael, from MiBench) of
TACLeBench's 32,768-byte cipher text: `rijndael_dec_init` (the pseudo-file, the
key from its 64 hexadecimal digits), then `rijndael_dec_main`: the key schedule
(`e_key`, 60 words, through the `fl_tab` S-box tables and `rcon_tab`) and the
decryption schedule (`d_key`, `inv_mcol` through `im_tab`), then the file
decrypted block by block after its IV block (2,047 blocks of 14 rounds of
`it_tab` lookups, the last `il_tab`), each xor-ed with the previous cipher
block (two input buffers whose pointers swap), the checksum adding up each
decrypted block's last byte before the xor.
The input, the key and the buffers are bytes, one per `U32` slot of an
`Array<U32>`; the key schedules are `Array<U32>`s of words; the tables
(`it_tab`, `il_tab`, `im_tab`, `fl_tab`, `rcon_tab`) are one `Array<U32>`, each `[4][256]` table at its own offset, built
at startup from aestab.h's data (`f_table` etc.) by the rotations and shifts its
macros (`r0` .. `r3`, `w0` .. `w3`) apply.

Deviations:
- `word` is `unsigned long` in aes.h; TACLeBench targets 32-bit machines, where
  that is 32 bits, so the driver makes it (and the `unsigned long`s that hold
  words) `unsigned int` (on a 64-bit host the 8-byte loads and stores of
  `word_in`/`word_out` would be wrong). The port's words are `U32`s, loaded and
  stored as 4 little-endian bytes.
- Run k xors the input with k first: TACLeBench's init xors it with a
  `volatile int x = 0`; the driver xors with `x ^ run` (the size is left
  alone), cumulatively from run to run, so every run's input differs.
- The checksum (`rijndael_dec_return`: 262180) holds for run 0 only, the run on
  TACLeBench's input; the driver checks it on stderr. decfile's `-10` branch
  (a partial first block) is kept.
- TACLeBench's key is 32 bytes, so `set_key` only ever takes its `Nkey = 8`
  case and the cipher its `Nrnd = 14` case, which falls through the cases for
  12 and 10 rounds: the port has those paths only (14 rounds in a row); the
  cases for 16- and 24-byte keys are left out. `init`'s error returns (a bad
  hexadecimal digit, a bad key length) are left out too: the key is a constant.
  `set_key`'s argument check is kept.
- `b0`/`b1` (`word[4]`, indexed by constants) are four `U32` values; each
  round reads its 4 key words once. The key schedule loop reads the 8 words of
  `kf[0 .. 7]` and writes the 8 new ones (the C reads back what it wrote, same
  values).
- The checksum starts from 0 every run; every run's checksum is folded into a
  hash (`h = h * 31 + checksum`, 32-bit), printed with the run count.
- The driver is one file: aes.h, aes.c, rijndael_dec.c, with aestab.h, rijndael_dec_libc.c and
  input_small_enc.c included.
- `expected.txt` is `reference/rijndael_dec/rijndael_dec_driver.c`'s output at 7000 runs;
  the port prints it on bendlang main and on opt/integration.

## rijndael_enc

AES-256 encryption in CBC mode (Brian Gladman's Rijndael, from MiBench) of
TACLeBench's 31,369-byte text: `rijndael_enc_init` (the pseudo-file, the key
from its 64 hexadecimal digits), then `rijndael_enc_main`: the key schedule
(`e_key`, 60 words, through the `fl_tab` S-box tables and `rcon_tab`), an IV
from `rijndael_enc_fillrand`'s PRNG, then the file encrypted block by block
(1,961 blocks of 14 rounds of `ft_tab` lookups, the last `fl_tab`), the
checksum adding up each cipher block's last byte.
The input, the key and the buffers are bytes, one per `U32` slot of an
`Array<U32>`; the key schedule `e_key` is an `Array<U32>` of words (`d_key`,
unused when encrypting, is left out); the tables
(`ft_tab`, `fl_tab`, `rcon_tab`) are one `Array<U32>`, each `[4][256]` table at its own offset, built
at startup from aestab.h's data (`f_table` etc.) by the rotations and shifts its
macros (`r0` .. `r3`, `w0` .. `w3`) apply.

Deviations:
- `word` is `unsigned long` in aes.h; TACLeBench targets 32-bit machines, where
  that is 32 bits, so the driver makes it (and the `unsigned long`s that hold
  words) `unsigned int` (on a 64-bit host the 8-byte loads and stores of
  `word_in`/`word_out` would be wrong). The port's words are `U32`s, loaded and
  stored as 4 little-endian bytes.
- Run k xors the input with k first: TACLeBench's init xors it with a
  `volatile int x = 0`; the driver xors with `x ^ run` (the size is left
  alone), cumulatively from run to run, so every run's input differs.
- `rijndael_enc_fillrand`'s PRNG state is static in the C, so it carries on
  from run to run in the driver and in the port: every run has another IV. Its
  `r[4]` is a 4-slot `Array<U32>`, written as one little-endian word as the C's
  `*(word *)r` does.
- The checksum (`rijndael_enc_return`: 249509) holds for run 0 only, the run on
  TACLeBench's input; the driver checks it on stderr.
- TACLeBench's key is 32 bytes, so `set_key` only ever takes its `Nkey = 8`
  case and the cipher its `Nrnd = 14` case, which falls through the cases for
  12 and 10 rounds: the port has those paths only (14 rounds in a row); the
  cases for 16- and 24-byte keys are left out. `init`'s error returns (a bad
  hexadecimal digit, a bad key length) are left out too: the key is a constant.
  `set_key`'s argument check is kept.
- `b0`/`b1` (`word[4]`, indexed by constants) are four `U32` values; each
  round reads its 4 key words once. The key schedule loop reads the 8 words of
  `kf[0 .. 7]` and writes the 8 new ones (the C reads back what it wrote, same
  values).
- The checksum starts from 0 every run; every run's checksum is folded into a
  hash (`h = h * 31 + checksum`, 32-bit), printed with the run count.
- The driver is one file: aes.h, aes.c, rijndael_enc.c, with aestab.h, rijndael_enc_libc.c and
  input_small.c included.
- `expected.txt` is `reference/rijndael_enc/rijndael_enc_driver.c`'s output at 7500 runs;
  the port prints it on bendlang main and on opt/integration.

## statemate

Code generated by STARC (C-LAB, Friedhelm Stappert) from a statechart of an
experimental car window lift controller (MRTC's statemate): 100 steps, each
running the dummy motor chart `FH_STEUERUNG_DUMMY`, entering the charts that
are not active, running `FH_DU`'s static reactions on the CAN and discrete
switch signals, then the four charts `KINDERSICHERUNG_CTRL` (child lock),
`FH_TUERMODUL_CTRL` (the window: open, close, tip and manual modes, reverse),
`EINKLEMMSCHUTZ_CTRL` (anti-pinch) and `BLOCK_ERKENNUNG_CTRL` (blocking
detection), each a nest of switches on next-state variables and guarded
transitions, copying 12 signals from the FH_TUERMODUL module to FH_DU and 4
back around each chart, and ending by saving the `_old` values and the
`_copy` values. The bit list `char statemate_bitlist[64]` is an
`Array<U32>`; the program's ~100 scalar globals are five `Data` records
threaded with it (`Tm`: clock, step loop and timers; `Ns`: the 16
next-state variables; `Ct`: the charts' counters and flags; `Tu` and `Du`:
the FH_TUERMODUL__ and FH_DU__ signals), read and written through accessor
defs, with the blocks of copies as one def each. Every `if`/`else if` is a
def (through the templates `when`, `pick`, `onbit`), every `switch` a match
on the next-state value. The accessors, the blocks of copies and the hashes
were written by a script; the charts by hand from the C.

As in TACLeBench (and MRTC's original), the step copies each chart's active
bit from its `_old` bit, which nothing ever sets, so the four charts' bodies
are never entered (the port compiles them all, and they run only their
activity tests); and each step sets `SFHZ_old = SFHZ` right after `SFHZ =
SFHZ_copy` (likewise for SFHA, MFHZ, MFHA and BLOCK), so the charts' edge
conditions on the signals they drive themselves could not fire either (those
on inputs could). The port keeps both. The chart code was
checked anyway: with the active bits forced on (and FH_TUERMODUL_CTRL started
in INITIALISIERT, the KINDERSICHERUNG sub-charts in their states 1), the
port and a correspondingly changed driver gave the same hash over 200,000
runs (test variants, not kept).

Deviations:
- TACLeBench's inputs are all 0 (uninitialised globals) and constant. Run k
  sets, at the start of each step, the inputs `FH_DU__S_FH_TMBFZUDISC`,
  `_TMBFAUFDISC`, `_TMBFZUCAN`, `_TMBFAUFCAN`, `_ZUDISC`, `_AUFDISC` and
  `FH_TUERMODUL__KL_50`, `_EKS_LEISTE_AKTIV`, `_FT` (bits of a hash g of k and
  step / 4, so each holds 4 steps), `FH_TUERMODUL__POSITION` ((g >> 9) mod
  420), `FH_TUERMODUL__I_EIN` ((g >> 20) & 15) and `FH_DU__DOOR_ID` (k & 1).
  The clock stays at 1, as TACLeBench patched it.
- Every run starts from the program's initial state (`statemate_reset` in the
  driver clears every global, then `statemate_init` runs).
- The `unsigned long` timers are U32s (they hold 0 or 1); `time - x >= 500`
  and `time - x == d` give the same results.
- The C's nested `if (a) { if (b) .. }` in FH_DU's static reactions is one
  condition `a && b` here.
- After every run, every variable (the records' fields in order: Tm, Ns, Ct,
  Tu, Du) and `statemate_return`'s bit-list checksum are folded into a hash
  (`h = h * 31 + x`, 32-bit), printed with the run count. The driver checks
  `statemate_return` on stderr (0 runs flagged: the bit list is the same for
  every input).
- `expected.txt` is `reference/statemate/statemate_driver.c`'s output at
  2,000,000 runs.

Integration is 6x slower here (27.8 vs 4.6 Gcycles, 4.3x the instructions;
rerun confirmed). Stubbing parts of the step out (timing only): without the
four chart calls integration is faster than main (2.8 vs 3.2 Gcycles), and
`kindersicherung` alone or `tuermodul` alone brings back the whole slowdown
(24.6 and 25.1 Gcycles vs 3.8 and 3.3 on main), while `einklemmschutz` or
`block_erkennung` alone does not (2.7, 2.9 vs 3.7, 3.7). At run time each of
these only reads one or two bits and returns the state (`onbit(~ks.on, ~id,
bit(s, 10))`); what differs is the size of the never-taken branch, a large
tree of template (`when`/`pick`/`onbit`) instantiations over the `St`
record. Not reduced further.

## lift

Martin Schoeberl's controller of a factory lift (14 levels and a load
position), ported to C by Benedikt Huber: 1001 ticks of 10 ms, each reading
the 10 digital inputs through a 3-sample majority vote (`ctrl_get_vals`),
running one controller step (`ctrl_loop`: take a command from the buttons, or
count the motor's impulses and start, run or stop the motor towards the
target count; then find the level from the count and light its LED) and
packing the motor outputs and the 14 LEDs into a word that is added to the
checksum (`ctrl_set_vals`). The I/O arrays (`ctrl_io_in`, `_out`, `_analog`,
`_led`) and the level table `levelPos` are `Array<U32>`s in a record `Io`,
with the two delayed input words; the controller's 14 int globals are a
record `Ctl`, read and written through accessor defs. The C's if/else chains
are def chains, one def per test of an input, and `check_run`'s command
chain is a match on the command.

Deviations:
- TACLeBench feeds a zero stimulus (`simio_in = 0` every tick), so the lift
  never moves. Run k feeds, at tick i, an impulse-sensor square wave of
  period 4 (bit 0) and, from a hash g of (k, i / 8): one of the five buttons
  (bits 4 .. 8) with probability 1/4, the load sensor with 1/8, the top
  sensor with 1/64 and the bottom sensor with 1/32. The motor runs in about
  60% of the ticks and the lift reaches levels 1 to 4. The analog inputs stay
  0, as in TACLeBench.
- Every run starts from the program's initial state (`lift_reset` in the
  driver clears every global, then `lift_init` runs), where TACLeBench's
  `lift_init` leaves the I/O arrays, `dbgCnt`, `level` and `endCnt` as the
  last run left them; with one run nothing changes. The driver checks on
  stderr that one run with the zero stimulus still gives TACLe's checksum
  (`lift_return` 0).
- The simulated hardware outputs `simio_out` and `simio_led` (written, never
  read) and the XOR with a volatile 0 mask in `lift_init` are not kept; the
  output word goes straight to the checksum, as `simio_led` does in the C.
- The if/else statements that only choose a value (`++cnt` or `--cnt`, the
  GO_LOAD command, `newLevel`, `endCnt = +-one_level`) are selects
  (`Bool.pick`) of the two values; the other ifs are branches.
- Every run's `lift_checksum` and final position count `cnt` are folded into
  a hash (`h = h * 31 + x`, 32-bit), printed with the run count.
- `expected.txt` is `reference/lift/lift_driver.c`'s output at 40,000 runs
  (the driver `#include`s liftlibio.c and liftlibcontrol.c unchanged).
- Licence: GPL-3.0-or-later, as lift is.

## powerwindow

Simulink/Stateflow-generated code (CoSys-Lab, University of Antwerp) for the
power windows of a car: the driver's window and three passengers' windows,
stepped every 5 ms over 977 steps of recorded inputs (switches and the
end-of-range and motor-current sensors). The driver model debounces the
driver's eight up/down switches (one pair per window) and runs the driver's
window; each passenger model debounces the passenger's two switches, merges
them with the driver's debounced pair for that window (control exclusion) and
runs its window. A window is a Stateflow chart (Logic: Neutral, Up with
InitUp/AutoUp/Up, Down with InitDown/AutoDown/Down; Sensing: Start,
SensePinch, SenseEnd; leaving to Pinch or EndReached for a while) triggered on
both edges of a 50 ms pulse, and a debounce is a chart on a 10 ms pulse with
temporal counters. Every step runs 14 debounces, 3 exclusions and 4 window
charts; every run first copies the 22 input sequences into the arrays the
models read, as `powerwindow_main` does.

In Bend each model's state is a record threaded through the steps: `Deb` (a
debounce's DWork and trigger state), `DQ` (a debounce with its block output
Q), `Ctl` (a window chart's DWork, trigger state and its five outputs), `Drv`
and `Psg` (the driver and passenger models); the input structs are `U10` and
`U4`, the driver model's outputs `Y`. The 22 input arrays (`*_Input_*`) are
one `Array<U32>` with each sequence 1024 slots apart, and the 22 input tables
(`*_Array`) another, one byte per slot. The generated code's switches become
`match`es on the U32 state codes, with its constants as literals, and its
`if`s matches on Bools.

Upstream quirks kept as they are (they change what is computed, so a port
must keep them):
- `powerwindow_input_initialize_DRV` copies the back-right Up table into the
  back-left Down input (over the back-left Down copy), so the driver model's
  back-right Up input stays 0, and copies the driver's current table onto
  itself, so the driver's current input stays 0 (no pinch or overcurrent
  ever on the driver's window).
- In each passenger model the up and down debounces step the same block
  output Q (`debounce_Up` is handed `Debounce_Down_DWORK1.rtb`), so the
  "debounced up" signal is the shared Q after the up step; the up debounce's
  own Q is never read and is left out.

Deviations:
- Run k copies every input sequence rotated left by k mod 977 (the copy loop
  reads the table from index k, wrapping), so every run does the same 977
  steps and the same copies on different inputs; the self-copy of the driver's
  current table therefore rotates that (unread) table in place, as the C does.
- The step's 26 outputs (the driver model's Out1 .. Out11, then each
  passenger's window_up, window_down, overcurrent, pinch, wake) are packed in a
  word, bit 0 first, and folded into a hash (`h = h * 31 + word`, 32-bit)
  over every step of every run, printed with the run count.
- The map truth table (`rtCP_map_table`, 12 booleans) is a `match` on the
  index instead of an array (Bend has no global arrays).
- Left out, as they do nothing: the error-status pointers and `rtm` structs,
  the `OverrunFlag` checks (always false on entry), the terminate functions,
  the unused `controlexclusion_U_*_DRV_Input_*` arrays; the memsets of the
  model initializers are the records' fresh zero values (`powerwindow_init`
  runs every run, as upstream's main runs it once before `powerwindow_main`).
- Helper defs split the charts' nested switches (Bend matches a parameter or
  pattern variable, never a computed value), and the map reads come before the
  pulse generator update in the window step (independent).
- `expected.txt` is `reference/powerwindow/powerwindow_driver.c`'s output at
  9000 runs (the driver includes the other `.c` files); `powerwindow_return`
  (always 0) is checked on stderr. The port matched the driver at 1, 2000 and
  9000 runs.

## debie

The debie1 benchmark: the on-board software of the DEBIE-1 instrument, a
detector of micro-meteoroids and space debris that flew on ESA's PROBA-1, as
Tidorum Ltd reduced it to a single-threaded benchmark, run by its test harness
(`harness.c`) on simulated hardware. **This software is based on the DEBIE-1
on-board software developed by Space Systems Finland Ltd for Patria Aviation
Oy** (the Terms of Use require this sentence in any publication of the program
or of results obtained with it; LICENSES/tacle-debie-terms).

The harness's test round sends telecommands through the TC interrupt (parity
and validity checks against `TC_look_up`) to the TC task (SU settings and
classification coefficients, time setting, code and data memory patches,
memory reads, SU switching, acquisition start and stop), runs register,
science-data and memory-dump telemetry two octets per TM interrupt, triggers
hits (the hit trigger interrupt's five A/D conversions, then the acquisition
task's event record: classified through `event_class`, a float quality number,
a checksum, recorded in the science data, where the least valuable record
gives way once it is full), and runs health monitoring (the code checksum,
voltage and temperature measurements through the A/D converter, SU high- and
low-voltage checks, the SU self tests) with and without injected errors and
interrupting hits. The simulated A/D converter and event sensors draw their
values from the harness's table `ad_random`. Every check of the harness
(24,737 in the first round, about 24,880 in each later one) is counted; all pass.

In Bend the scalar state of each module is a record (`HA`, `HB`: the
harness's simulated hardware; `T`: tc_hand.c and telem.c; `D`: measure.c,
health.c and hw_if.c), and the machine `M` holds them with `telemetry_data`
and `science_data` as `Array<U32>`s of their octets in the C's x86 layout (120
and 35,352 octets; fields little-endian, padding kept at 0), `data_memory`
(64 KB) as an `Array<U32>`, `event_queue` as an `Array<Ev>` of event records,
the small arrays (mailboxes, A/D delays and limits, `SU_state`,
`ADC_result`, `memory_transfer_buffer`, `TC_look_up`) in one `Array<U32>`, and
the two constant tables in another. Code reads a value as `M & U32` and goes
on in a helper def or a lambda.

Deviations:
- Runs: the x86 target runs the test round once (`TARGET_REPEAT_TEST` is 0);
  the port runs RUNS rounds one after the other, as the arm7-lpc2138-mam
  target's `TARGET_REPEAT_TEST` (1) does, each from the state the last one
  left: the random table goes on, `internal_time` counts on, the science data
  starts with the last round's events, so each round's input differs. The
  work per round varies by some per cent: the two health-monitoring error cases
  run until 20 errors, which takes a varying number of monitoring seconds.
- Output: the round count, the checks of all rounds (the count at each round's
  last `Report_Checks`), the failed checks (0) and a hash `h = h * 31 + x`
  (32-bit) after each round of `telemetry_data`, `science_data` and
  `data_memory` (all octets), then the round's checks, the failed checks,
  `internal_time`, `total_adc_hits` and `mail_overflows`.
- Left out, as they do nothing in this build: the harness's kernel, interrupt
  mask, delay and wait operations (`ShortDelay`, `WaitTimeout`,
  `SetInterruptMask`, ...), its trace output (`TRACE_HARNESS` is off), the
  problem markers (`FOR_PROBLEM`, `CASE`), the register writes it ignores
  (peak-detector and delay-counter resets, `UPDATE_ADC_CHANNEL_REG`,
  `SET_SU_SELF_TEST_CH`, `Set_DAC_Output`, the watchdog), the variables only
  they touch (`ad_converting`, `EA`), and the reboot marker (`TARGET_REBOOT`;
  `Reboot`'s checksum-reset assignment is kept).
- Not ported, never called by the harness: `Init_DPU` with `Check_RAM` and
  the RAM tests, `CopyProgramCode`, `GetVoltageStatus`,
  `SelectStartSwitchLevel`, `SelectTriggerSwitchLevel`, `DAC_SelfTest`.
  `Boot` runs once, from the power-up reset (`s_w_reset` is 0); its branches
  for the other resets are left out.
- Pointers: `telemetry_pointer` and `telemetry_end_pointer` are (object,
  offset) pairs (telemetry_data, science_data or data_memory); the C compares
  them only when both point into the same object, so the port compares
  offsets.
- `UpdateTarget`'s 52 per-SU setting cases are one computed case (the TC
  address's high nibble is the SU, the low nibble the field, at offset low + 1
  of the SU's settings, the three thresholds also written to the trigger
  level registers); `TC_look_up` is filled from a function of the TC address
  that gives the same table; `SetTriggerLevel` returns no execution_result (no
  caller reads it). `ad_random` and `event_class` are loaded from strings at
  start.
- Floats: `GetQualityTerm` and `CalculateQualityNumber` compute in F32; the C
  mixes double (`AMPLITUDE_DIVIDER` is 16.0, and the 25.0 and 0.5 constants)
  into float. Every value is a multiple of 1/16 below 256 (at most 250), exact
  in both, so the quality numbers are the same.
- `expected.txt` is the output of `reference/debie/debie_driver.c 20`, which
  builds the upstream x86 program as one unit and changes it only through
  macros (target hooks, the repeat, `main` renamed); it was checked to match
  the port at 1, 10 and 20 rounds, and the first round reproduces upstream's
  check count (24,737) and final `internal_time`.

Known compiler issues (kept out of the port):
- `@unsafe def f(..., +k: S -> U32 -> S)` is accepted, while the same def
  without `@unsafe` is refused ("+k can be used many times, so its type must be
  Data"); calling `k` twice when it captures a variable then stops the program
  with "bend: runtime fail-stop". Minimal example (prints nothing, fails):

  ```
  import Base
  type S is Data:
    S{a: U32, b: U32}
  def S.setb(s: S, x: U32) -> S:
    match s:
      case S{a, _}:
        S{a, x}
  @unsafe def loop(n: Nat, +i: U32, s: S, +k: S -> U32 -> S) -> S:
    match n:
      case 0n:
        s
      case 1n+p:
        loop(p, (i + 1 : U32), k(s, i), k)
  @unsafe def go(s: S, +c: U32) -> S:
    loop(4n, 0, s, s => +i => S.setb(s, (i + c : U32)))
  ```

  The port uses no reusable function parameter (loops are written out).
- opt/integration: the C it emits for this program crashes clang (Apple
  CommandLineTools clang, "PLEASE ATTACH THE FOLLOWING FILES TO THE BUG
  REPORT"; emit 3.5 s); bendlang main builds and runs it.

## papabench/autopilot and papabench/fly_by_wire

PapaBench is the software of the Paparazzi UAV (a Twinstar 3 model aircraft) as
it flew in 2003: two programs, each on its own AVR microcontroller, linked by
SPI. `fly_by_wire` (ATmega8) decodes the radio receiver's PPM signal, drives the
servos, and switches between manual control, the autopilot's commands, and a
failsafe. `autopilot` (ATmega128) reads the infrared attitude sensors and the
GPS, estimates position and attitude, flies the flight plan of the Braunschweig
MAV competition (6 blocks of stages: take-off, waypoints, an 8 shape, circles,
return home), runs the roll, pitch, course, altitude and climb loops, sends
telemetry through a modem, and exchanges commands with the fly-by-wire.

Upstream, both are interrupt-driven `while (1)` loops over hardware registers
(`#include`d from avr-libc), and do nothing meaningful on a host: the main loops
wait for timer flags and interrupts that never come. TACLeBench lists them as
"parallel" benchmarks for WCET analysis, not runnable programs. So each port has
a driver (`reference/papabench/<prog>/<prog>_driver.c`) that copies the
program into one C file, makes the registers plain variables (PapaBench's
README: "they may be simply considered as simple memory accesses"), splits
`main` into its initialisation and one pass of its loop, and appends a
deterministic simulation of the hardware around it. The Bend port follows the
driver, program and simulation.

### The simulations

One tick is one Timer2 overflow (1024 * 256 cycles of the 16 MHz clock, 61 Hz),
the rate of both programs' periodic tasks.

autopilot, per tick: one sweep of the 8 ADC channels (the two infrared sensors
move as triangle waves); one UBX message from the GPS through the UART receive
interrupt (POSUTM, STATUS, VELNED in turn, 4 Hz: the aircraft waits at home,
then flies an integer Minsky circle, climbing, then 10 m up and down; every 53rd
STATUS has a bad checksum); one pass of the main loop; the SPI exchange with the
fly-by-wire if `link_fbw_send` started one (a pilot's script of radio channels:
manual, then auto1 with the ground calibration, then auto2 with a take-off; in
flight auto1 for 1024 of every 8192 ticks with the in-flight calibration on, the
GAIN1 stick pushed for 100 of every 1024; every 97th frame has a bad checksum);
80 bits of the modem clock interrupt (4800 baud). It prints the tick count, a
hash of every bit the modem sends (the telemetry) and a hash of every byte sent
to the fly-by-wire.

fly_by_wire, per tick: the input-capture interrupt for every edge of the PPM
signal that falls in the tick (a 25 ms frame of 9 pulses from a pilot's script;
mode manual for 700 of every 2000 frames; one pulse of every 50th frame too
short and of every 73rd too long; frames 1000-1029 and 4000-4299 of every 5000
lost, so the radio goes stalled and really lost); one sweep of the 6 ADC
channels (the supply voltage drifts); on every third tick the 23-byte SPI
exchange with the autopilot (its commands from a script; every 97th checksum
wrong; exchanges 500-539 of every 600 missing, so the link stalls and the
failsafe takes over in auto mode); one pass of the main loop; the servo
output-compare interrupt for every compare that falls in the tick (the pulse
train of the 4017 decade counter, 10 servos). It prints the tick count, a hash
of OCR1A after every compare (the servo pulse train) and a hash of every byte
sent to the autopilot. The drivers print diagnostics on stderr (mode and
radio/link state counts, flight-plan blocks visited, non-finite floats: 0).

### In Bend

Module state (each .c file's globals and statics) is a record per module; the
programs' state is a record of them (`S`), threaded through every function with
the Arrays beside it (`W`). Arrays where C has buffers indexed at run time:
autopilot's modem `tx_buf` (256 bytes), `ubx_msg_buf`, the ADC averaging buffers
and `adc_samples`; fly-by-wire's `servo_widths`, its ADC buffers and
`adc_samples`. The inter-MCU message (`struct inter_mcu_msg`, accessed both by
field and byte by byte through a `uint8_t *`) is a record with byte read/write
functions (little-endian, as the AVR). `ppm_pulses` and `last_radio` (9
channels, read by constant index) are records. C `int`s are `U32` in two's
complement, with `int16_t`/`uint8_t` truncation where the C truncates. Floats
are F32.

Deviations from TACLeBench's C (in the drivers too, each changed line marked):
- The simulation harness (above), and `main` split into init and one loop pass.
  Registers are plain variables; writes that only configure hardware (port
  directions, timer modes, interrupt enables, the 4017 reset pin, `FOC1A`) are
  kept in the C driver and left out of the Bend port, as nothing reads them.
  SPDR is two registers on the AVR (a write sends, a read gives the byte
  shifted in); the drivers read the received byte from `spi_rx`.
- `timer_periodic` clears TOV2 by writing 1 to it (write-one-to-clear); as a
  plain variable the flag stays set, and the drivers run one loop pass per
  overflow, so it is true once per tick. In the Bend ports, it is true.
- double is float: avr-gcc's double is 32 bits, so every floating constant has
  an `f` and the autopilot's math library (`pp_sin`, `pp_atan2`, `pp_sqrt`)
  takes and returns float; expected.txt comes from this float C.
- autopilot: `pp_sqrt`'s body is under `#if 0` upstream (the function returns
  nothing); the driver compiles it (5 Newton steps from `frexpf`/`ldexp`), the
  port computes `frexpf`/`ldexp` on the float's bits (positive normal inputs,
  the only ones it gets). `pprz_mode_update` has a `;` before `else` upstream (it
  does not compile): removed. The C99 `inline` functions of main.c are `static
  inline`. `int32_t` is `long` in sw/include/inttypes.h (64 bits on a host): the
  driver uses <stdint.h>. The GPS is UBX (`-DUBX`), as PapaBench's AADL model
  says. gps_ubx.c and modem.c share the globals `ck_a`/`ck_b`; their uses never
  interleave (the UBX parser resets them at its sync byte, the modem at each
  message start), so the port keeps two pairs.
- autopilot quirks kept as upstream: the infrared range clamp tests
  `IR_RAD_OF_IR_MIN_VALUE` while airframe.h defines `IR_RAD_OF_IR_MIN_VAL`, so
  it is compiled out; flight-plan block 1's `while_3` label lacks a
  `nav_stage = 0`, so stage 3 runs on to stage 4 and the next block;
  `estimator_psi` stays 0; `auto_pitch` is never set, so its climb branch is
  dead (ported anyway); `estimator_t` and `adc_samples` are written, never read
  (ported). `GAZ_THRESHOLD_TAKEOFF` is `(pprz_t)(MAX_PPRZ * 0.9f)`.
- fly_by_wire: `servo_transmit` (the only UART output besides the boot banner)
  is unreachable (`_20Hz` is below 3 when `fbw_schedule` tests it), so the UART
  sends only the constant boot banner: the driver keeps uart.c but does not
  simulate its transmit interrupt, and the port leaves the UART out.
  `SpiIsSelected()` is false whenever the main loop runs in the simulation (the
  exchange is atomic between loop passes), so the port drops that test.
  `VoltageOfAdc(sum / AV_NB_SAMPLE)` expands to a float division
  (`0.0175f * sum / 32 + 0.088f`), kept.
- autopilot port only: the state `S` is one flat record, every module inline
  (161 words). Its C crashes clang ("live register clobbered by inserted
  prologue instructions") on bendlang main before 21512514 (#2426, which fixed
  that); (a) in the table is its time on 21512514, not 7b935ffd. An earlier
  version kept most modules behind a pointer to avoid the crash: 0.99 s.

expected.txt: `reference/papabench/autopilot/autopilot_driver.c 350000` and
`reference/papabench/fly_by_wire/fly_by_wire_driver.c 3500000` (cc -O2,
`#pragma STDC FP_CONTRACT OFF`); both ports print them on bendlang main and on
opt/integration.

## rosace

ROSACE (ONERA's Research Open-Source Avionics and Control Engineering case
study) is a longitudinal flight controller for a civil aircraft: an engine and
an elevator model, the aircraft's flight dynamics, five 100 Hz filters, an
altitude hold, vertical-speed and airspeed controllers, at 200, 100, 50 and
10 Hz. Prelude compiles it into five POSIX threads that talk through double
and triple buffers (a write cell, a read cell, writes on every other instance,
`com_patterns.h`); TACLeBench splits the threads into five standalone programs
`thread1`..`thread5`, each running one thread's tasks over the 60,000 steps
(300 s at 200 Hz) of a simulation, in double, with a copy of a float math
library (`math_all.c`, fdlibm). Alone, a thread's inputs from other threads are
never written: they stay at their initial values (0.0, or the trim values of
the triple buffers).

Two ports: `rosace/thread1` and `rosace/thread2`.
- thread1: engine (200 Hz), vertical-speed filter (100 Hz), airspeed command
  (10 Hz), airspeed controller and its throttle output (50 Hz), the output
  record copy. The filter filters 0.0 and the controller sees Va_f = 0: the
  throttle command ramps with the controller's integral and the engine follows
  it.
- thread2: elevator and aircraft flight dynamics (200 Hz), altitude filter
  (100 Hz), altitude command (10 Hz), altitude hold, vertical-speed controller
  and its elevator output (50 Hz). With the other threads' filters missing the
  controller sees Vz_f = q_f = az_f = 0 and the thrust stays at its trim value,
  so the aircraft climbs, stalls and tumbles (theta reaches about 24 rad, alpha
  about +-pi/2): a chaotic but deterministic trajectory, and the trigonometry
  reduces its arguments (fdlibm's medium path) in most later steps.
- thread3, thread4, thread5 are not ported: each runs one 100 Hz filter (q,
  Va, az) on an input buffer only thread 2 writes, so alone it filters
  0.0 for 30,000 calls. q_filter and az_filter start at 0 and output exactly
  0.0 every time; Va_filter starts at Va_eq = 230 and decays freely (subnormal
  from call 4,064 on) into a buffer nothing reads. No command input reaches
  them, so no run can differ from another, and the work (one 2nd-order filter
  and the buffer protocol) is already in thread1's vertical-speed filter and
  thread2's altitude filter. The driver still runs them (`./a.out 3|4|5 RUNS`;
  hashes 0, run-independent, 0).

Deviations (both ports):
- Float instead of double (TACLeBench's `USE_FLOAT` switch in `types.h`, which
  also selects math_all.c's float functions): every value is an F32 and every
  operation a float operation, in C's order; the driver is compiled with
  `FP_CONTRACT OFF` and its double literals that enter arithmetic made float.
  Static initialisers are double literals rounded to float once.
- thread2 ports the math_all.c functions it calls (`sinf`, `cosf` with their
  kernels and `__ieee754_rem_pio2f`, `atanf`, `sqrtf`, `powf` with `scalbnf`,
  `copysignf`, `isinff`, `fabsf`) branch for branch, bit-exact. Not ported:
  the large-argument reduction of `__ieee754_rem_pio2f` (|x| > 2^7 pi/2 =
  201.06, `__kernel_rem_pio2f`, which TACLeBench bounds at 0 iterations); in
  the port it gives NaN. The driver reports the largest sinf/cosf argument on
  stderr (23.99 over the 80 runs).
- Run k is a fresh simulation (every static and global reset) with a command
  set from k: thread1 the airspeed command Va_c = 0.25 k, thread2 the altitude
  command 11000 - 0.5 (k mod 13) (11000 in run 0, as TACLeBench). thread2's
  13 commands are the ones of that form under which its tumbling aircraft stays
  bounded; from 11000 - 6.5 on, some runs blow up (theta to 10^6 .. inf, then
  NaN), which would also need the unported large-argument reduction.
- The actuator outputs (`output_delta_th_c`, `output_delta_e_c`, empty in
  TACLeBench) and, at the end of each run, the buffers the thread writes for
  the others are folded into a hash (`h = h * 31 + IEEE bits`, 32-bit), printed
  with the run count.
- The communication buffers are small records (`B2`, `B3`) whose cells are
  picked by index, not Arrays: two or three cells, read and written once per
  task call, are not the workload.
- Each task function of `assemblage.c` has the `assemblage_includes.c` node it
  calls written in place (thread2's flight dynamics is its own function); the
  step loop calls the tasks directly under the same modulo tests as
  `ros_thN.c`, instead of through a task table. `must_write` is computed for
  the one pattern every buffer uses (no prefix, {true, false}): instance n
  writes iff n is even.
- Dead code is dropped: instance counters nobody reads, the dead static `Time`
  of `aircraft_dynamics`, the empty `write_outputs`, the filter and controller
  variants at other rates.
- fdlibm's constant tables indexed by computed values (`npio2_hw`, `atanhi`,
  `atanlo`, powf's `bp`, `dp_h`, `dp_l`) are functions matching on the index.
- `expected.txt` is `reference/rosace/rosace_driver.c`'s output at each port's
  RUNS (`./a.out 1 4096`, `./a.out 2 80`).
