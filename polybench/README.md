# PolyBench/C in Bend

Ports of the kernels of PolyBench/C 4.2.1-beta (the last release,
`polybench-c-4.2.1-beta.tar.gz` from https://sourceforge.net/projects/polybench/files/,
stamped May 10, 2016; sha256 `426519ee8443a5f2175de6a3e9328cda8917a5e33053d0e8f59855ab56d689a4`).
PolyBench is under the Ohio State University licence (`LICENSES/polybench-OSU`, a
BSD-style licence that allows redistribution with its notice), so each kernel's
`.c` and `.h` are copied into `<name>/reference/`, and PolyBench's `utilities/`
into `reference/utilities/`, unchanged apart from a header. All 30 kernels of the
release are ported; none was skipped (`medley/nussinov/Nussinov.orig.c`, an older
version of `nussinov.c` that the release ships beside it, is not a kernel of the
suite and is not ported). `core.txt` lists the four kernels of the quick set: a
dense factorisation (`lu`), an integer dynamic program (`floyd-warshall`), an
in-place stencil (`seidel-2d`) and a statistics kernel with square roots
(`correlation`).

The ports are sequential, as PolyBench is: no parallel `let`, so a run at the
default thread count takes the same time as at one thread and prints the same.
Several kernels are O(N^2) over one or two N x N matrices (`gesummv`, `atax`,
`bicg`, `mvt`, `trisolv`): they run in well under 0.5 s at any size whose
matrices fit in 256 MB (Bend arrays are powers of two), and the size is set by
memory instead.

| port | PolyBench kernel | size (no arguments) | PolyBench datasets (MINI / SMALL / MEDIUM / LARGE / EXTRALARGE) | Bend, 1 thread | PolyBench C, float |
|---|---|---|---|---:|---:|
| `lu` | `linear-algebra/solvers/lu` | N = 1000 | 40 / 120 / 400 / 2000 / 4000 | 0.83 s | 0.56 s |
| `floyd-warshall` | `medley/floyd-warshall` | N = 1500 | 60 / 180 / 500 / 2800 / 5600 | 1.13 s | 1.06 s |
| `seidel-2d` | `stencils/seidel-2d` | N = 1000, TSTEPS = 200 | 40x20 / 120x40 / 400x100 / 2000x500 / 4000x1000 | 1.23 s | 1.11 s |
| `correlation` | `datamining/correlation` | M = 1200, N = 1400 (LARGE) | 28x32 / 80x100 / 240x260 / 1200x1400 / 2600x3000 | 0.79 s | 0.83 s |
| `covariance` | `datamining/covariance` | M = 1200, N = 1400 (LARGE) | 28x32 / 80x100 / 240x260 / 1200x1400 / 2600x3000 | 1.09 s | 1.17 s |
| `gemm` | `linear-algebra/blas/gemm` | NI, NJ, NK = 1000, 1100, 1200 (LARGE) | 20x25x30 / 60x70x80 / 200x220x240 / 1000x1100x1200 / 2000x2300x2600 | 0.46 s | 0.11 s |
| `gemver` | `linear-algebra/blas/gemver` | N = 11000 | 40 / 120 / 400 / 2000 / 4000 | 0.51 s | 0.81 s |
| `gesummv` | `linear-algebra/blas/gesummv` | N = 8000 | 30 / 90 / 250 / 1300 / 2800 | 0.14 s | 0.19 s |
| `symm` | `linear-algebra/blas/symm` | M, N = 1000, 1200 (LARGE) | 20x30 / 60x80 / 200x240 / 1000x1200 / 2000x2600 | 0.42 s | 0.44 s |
| `syrk` | `linear-algebra/blas/syrk` | N, M = 1800, 1500 | 30x20 / 80x60 / 240x200 / 1200x1000 / 2600x2000 | 0.87 s | 0.99 s |
| `syr2k` | `linear-algebra/blas/syr2k` | N, M = 1200, 1000 (LARGE) | 30x20 / 80x60 / 240x200 / 1200x1000 / 2600x2000 | 0.59 s | 0.70 s |
| `trmm` | `linear-algebra/blas/trmm` | M, N = 1000, 1200 (LARGE) | 20x30 / 60x80 / 200x240 / 1000x1200 / 2000x2600 | 0.37 s | 0.38 s |
| `2mm` | `linear-algebra/kernels/2mm` | NI, NJ, NK, NL = 800, 900, 1100, 1200 (LARGE) | 16x18x22x24 / 40x50x70x80 / 180x190x210x220 / 800x900x1100x1200 / 1600x1800x2200x2400 | 1.14 s | 1.14 s |
| `3mm` | `linear-algebra/kernels/3mm` | NI, NJ, NK, NL, NM = 800, 900, 1000, 1100, 1200 (LARGE) | 16x18x20x22x24 / 40x50x60x70x80 / 180x190x200x210x220 / 800x900x1000x1100x1200 / 1600x1800x2000x2200x2400 | 1.76 s | 1.95 s |
| `atax` | `linear-algebra/kernels/atax` | M, N = 7600, 8400 | 38x42 / 116x124 / 390x410 / 1900x2100 / 1800x2200 | 0.12 s | 0.07 s |
| `bicg` | `linear-algebra/kernels/bicg` | M, N = 7600, 8400 | 38x42 / 116x124 / 390x410 / 1900x2100 / 1800x2200 | 0.09 s | 0.10 s |
| `mvt` | `linear-algebra/kernels/mvt` | N = 8000 | 40 / 120 / 400 / 2000 / 4000 | 0.22 s | 0.45 s |
| `doitgen` | `linear-algebra/kernels/doitgen` | NR, NQ, NP = 250, 220, 270 (EXTRALARGE) | 10x8x12 / 25x20x30 / 50x40x60 / 150x140x160 / 250x220x270 | 2.26 s | 2.60 s |
| `cholesky` | `linear-algebra/solvers/cholesky` | N = 1000 | 40 / 120 / 400 / 2000 / 4000 | 0.72 s | 0.48 s |
| `ludcmp` | `linear-algebra/solvers/ludcmp` | N = 1000 | 40 / 120 / 400 / 2000 / 4000 | 0.82 s | 0.60 s |
| `durbin` | `linear-algebra/solvers/durbin` | N = 40000 | 40 / 120 / 400 / 2000 / 4000 | 0.99 s | 0.61 s |
| `trisolv` | `linear-algebra/solvers/trisolv` | N = 8000 | 40 / 120 / 400 / 2000 / 4000 | 0.05 s | 0.04 s |
| `gramschmidt` | `linear-algebra/solvers/gramschmidt` | M, N = 1000, 1200 (LARGE) | 20x30 / 60x80 / 200x240 / 1000x1200 / 2000x2600 | 0.77 s | 0.91 s |
| `jacobi-1d` | `stencils/jacobi-1d` | N = 40000, TSTEPS = 40000 | 30x20 / 120x40 / 400x100 / 2000x500 / 4000x1000 | 0.85 s | 0.26 s |
| `jacobi-2d` | `stencils/jacobi-2d` | N = 1300, TSTEPS = 500 (LARGE) | 30x20 / 90x40 / 250x100 / 1300x500 / 2800x1000 | 0.93 s | 0.25 s |
| `fdtd-2d` | `stencils/fdtd-2d` | NX, NY, TMAX = 1000, 1200, 500 (LARGE) | 20x30x20 / 60x80x40 / 200x240x100 / 1000x1200x500 / 2000x2600x1000 | 0.90 s | 0.35 s |
| `heat-3d` | `stencils/heat-3d` | N = 120, TSTEPS = 500 (LARGE) | 10x20 / 20x40 / 40x100 / 120x500 / 200x1000 | 1.61 s | 0.42 s |
| `nussinov` | `medley/nussinov` | N = 2500 (LARGE) | 60 / 180 / 500 / 2500 / 5500 | 1.07 s | 1.07 s |
| `deriche` | `medley/deriche` | W, H = 7680, 4320 (EXTRALARGE) | 64x64 / 192x128 / 720x480 / 4096x2160 / 7680x4320 | 0.62 s | 0.82 s |
| `adi` | `stencils/adi` | N = 1000, TSTEPS = 100 | 20x20 / 60x40 / 200x100 / 1000x500 / 2000x1000 | 1.11 s | 1.41 s |

Times: one M4, the Bend program at one thread (`+RTS --threads 1 --gpu off`; the
ports are sequential, as PolyBench is, so the default thread count gives the same
time), and the whole PolyBench program (initialisation, kernel and dump) built as
below. The C time includes the initialisation, which is as long as the kernel in
some programs, as the Bend time does.

## Running

    bun <bend2>/bend2/main.ts polybench/lu/main.bend -o x.c
    cc -std=c11 -O3 -w x.c -o x -lpthread
    ./x +RTS --threads 1 --gpu off -RTS

Run with no arguments: every size is multiplied by the number of command-line
words (1 with no arguments), as in `perceus/`, so that no compiler sees a literal
size and folds the work.

## Output and expected outputs

PolyBench prints its live-out arrays (`print_array`, built with
`-DPOLYBENCH_DUMP_ARRAYS`) as text, every value with `%0.2f`. The ports print one
line per dumped array instead, `<name> <count> <hash>`, where `hash` is
`h = h * 31 + bits` (32-bit, wrapping) over the values in the order PolyBench dumps
them, `bits` being a float's IEEE bits (or an int's value). This checks every value
exactly, where the dump rounds to two decimals.

`expected.txt` is the output of PolyBench's own kernel, unchanged:
`<name>/reference/c/check.c` includes `dump-hash.h` (which reroutes `print_array`'s
`fprintf` calls to the hash) and then the kernel's `.c` file. It is built with
`-O2 -ffp-contract=off -DDATA_TYPE_IS_FLOAT -DPOLYBENCH_DUMP_ARRAYS` and the size
`-D` flags given in its header, with `reference/utilities/polybench.c`. The Bend
ports do the same floating-point operations in the same order, so their output is
bit for bit PolyBench's.

## Deviations shared by every port

- Values are `F32` (except in `floyd-warshall` and `nussinov`, which are integer
  kernels; their values are `U32`): Bend has no 64-bit float. PolyBench's default is `double`; the
  references are built with its own `DATA_TYPE_IS_FLOAT` option, which also makes
  `sqrt`, `exp` and `pow` the float functions. `-ffp-contract=off` keeps clang from
  fusing a multiply and an add into one rounding, which PolyBench's C does not ask
  for and Bend does not do.
- Sizes are run-time values (from the command line, above); PolyBench's are
  compile-time constants chosen by a dataset macro. The sizes are chosen so that the
  Bend program runs in 0.5 to 5 s at one thread; the table gives PolyBench's
  datasets.
- A matrix is one Bend `Array<F32>` with row stride n (the next power of two above
  its size). An element that a loop accumulates into (`A[i][j] -= ...` over k) is
  read once, accumulated in a local and written once, which is the same sequence
  of roundings; the C compiler does the same when it can.
- PolyBench's timer (`polybench_start_instruments` and the like) is not ported.

## `lu`

LU decomposition without pivoting, in place: for each row i, the entries left of
the diagonal are reduced by the rows above and divided by the pivot `A[j][j]`, the
others reduced. The matrix is `init_array`'s: a lower triangle with
`A[i][j] = (-j % n) / n + 1` for `j <= i` and a unit diagonal, multiplied by its
own transpose (`B[r][s] += A[r][t] * A[s][t]`, t outermost) and copied back. Size
N = 1000, between PolyBench's MEDIUM (400) and LARGE (2000, the default): LARGE
takes about 7 s in Bend.

Deviations:
- `init_array` sums `B[r][s]` with t as the outer loop; the port loops r, s, t and
  sums each `B[r][s]` in a local, t ascending from 0: the same additions in the same
  order per element. It returns B as the matrix instead of copying B into A.

## `floyd-warshall`

All-pairs shortest paths: for every k, i and j,
`path[i][j] = min(path[i][j], path[i][k] + path[k][j])`, on PolyBench's integer
matrix (`int` is its default type for this kernel): `path[i][j] = i * j % 7 + 1`,
or 999 where `i + j` is a multiple of 13, 7 or 11. Size N = 1500, between MEDIUM
(500) and LARGE (2800, the default; about 8 s in Bend).

Deviations:
- Values are `U32` (PolyBench: `int`); they stay between 1 and 1998, so nothing
  wraps and the comparison is the same. The reference is built without a
  `DATA_TYPE` flag, so as `int`, and hashes the values themselves.
- `path[i][k]` is read once per row: iteration k never changes it, since
  `path[k][k] >= 0`. The values are the same.

## `seidel-2d`

A Gauss-Seidel sweep of the 9-point stencil, in place, repeated TSTEPS times: every
inner cell becomes the mean of its 3 x 3 neighbourhood (the nine values summed in
the C's order, then divided by 9), the cells above and to its left already holding
this sweep's values. The grid is `init_array`'s, `A[i][j] = (i * (j + 2) + 2) / n`.
Size N = 1000 and TSTEPS = 200, between MEDIUM (400, 100) and LARGE (2000, 500,
the default; about 25 s in Bend).

Deviations:
- A sweep carries the 3 x 3 window along a row in locals and reads one new column
  of three cells per cell, where the C reads all nine from memory; the cell to the
  left is the value just written. The values read are the same.
- Both sizes are multiplied by the number of command-line words.

Note: the initial grid is bilinear, which this stencil maps to itself up to
rounding, and in F32 the grid stops changing between sweeps 50 and 100: the output
is the same for any TSTEPS from 100 on, though every sweep is still computed
(the run time grows with TSTEPS).

## `correlation`

The correlation matrix of N observations of M variables: the column means, the
column standard deviations (`sqrt` of the mean squared deviation, replaced by 1
where at most 0.1), the data centred and divided by `sqrt(N) * stddev`, then
`corr[i][j]` = the sum over k of `data[k][i] * data[k][j]` above the diagonal,
mirrored below it, with a unit diagonal. The data is `init_array`'s,
`data[i][j] = (i * j) / M + i`. Size M = 1200, N = 1400: PolyBench's LARGE, its
default.

Deviations:
- The sums that the C accumulates in `mean[j]`, `stddev[j]` and `corr[i][j]`
  accumulate in a local from 0, in the same order, and are written once.
- `sqrt(float_n)` is computed once rather than once per element; the same value.
- Both sizes are multiplied by the number of command-line words.

## `covariance`

The covariance matrix of N observations of M variables: the column means, the
data centred, then `cov[i][j]` = the sum over k of `data[k][i] * data[k][j]`,
divided by `N - 1`, for `i <= j`, mirrored. The data is `init_array`'s,
`data[i][j] = i * j / M`. Size M = 1200, N = 1400: PolyBench's LARGE, its
default.

Deviations:
- The sums that the C accumulates in `mean[j]` and `cov[i][j]` accumulate in a
  local from 0, in the same order, and are written once.
- Both sizes are multiplied by the number of command-line words.

## `gemm`

`C = alpha * A * B + beta * C` (alpha = 1.5, beta = 1.2): each row of C is scaled
by beta, then for each k, `C[i][j] += alpha * A[i][k] * B[k][j]` along the row,
in `gemm.c`'s loop order. The matrices are `init_array`'s. Size NI = 1000,
NJ = 1100, NK = 1200: PolyBench's LARGE, its default. The C time is short because
clang vectorises the row loop.

Deviations:
- `alpha * A[i][k]` is computed once per k rather than once per j; the same value.
- The three sizes are multiplied by the number of command-line words.

## `gemver`

Vector multiplication and matrix addition (alpha = 1.5, beta = 1.2):
`A += u1 v1^T + u2 v2^T`, `x += beta A^T y`, `x += z`, `w += alpha A x`, each in
`gemver.c`'s loop order, on `init_array`'s data. Size N = 11000, above
EXTRALARGE (4000): the work is O(N^2), and EXTRALARGE runs in 0.08 s in Bend.
PolyBench dumps only w.

Deviations:
- The eight vectors are one array, N apart (u1, v1, u2, v2, w, x, y, z).
- The sums that the C accumulates in `x[i]` and `w[i]` accumulate in a local, in
  the same order, and are written once.
- `init_array` divides a float by the double constants 2.0, 4.0, 6.0, 8.0 and
  9.0 and rounds the double result to float; the port divides in F32. The two
  agree on every value at this size (the outputs match), but the double rounding
  could differ on some other size.
- The size is multiplied by the number of command-line words.

## `gesummv`

`y = alpha A x + beta B x` (alpha = 1.5, beta = 1.2): each row accumulates
`tmp = A[i][j] * x[j] + tmp` and `y = B[i][j] * x[j] + y`, then
`y[i] = alpha * tmp + beta * y`, on `init_array`'s data. Size N = 8000, above
EXTRALARGE (2800): the work is O(N^2) over two N x N matrices. It runs in 0.14 s,
under the suite's 0.5 s floor: twice N would take 2 GB for the two matrices
(Bend arrays are powers of two), so memory, not time, sets the size.

Deviations:
- `tmp[i]` and `y[i]` accumulate in locals, in the same order; `tmp` is not kept
  as an array (only `y` is dumped).
- The size is multiplied by the number of command-line words.

## `symm`

Symmetric matrix multiply, `C = alpha A B + beta C` with A symmetric and only its
lower triangle read (alpha = 1.5, beta = 1.2): for each i and j, the `k < i` loop
adds `alpha * B[i][j] * A[i][k]` to `C[k][j]` and accumulates
`B[k][j] * A[i][k]` in `temp2`, then
`C[i][j] = beta * C[i][j] + alpha * B[i][j] * A[i][i] + alpha * temp2`. The data
is `init_array`'s (the upper triangle of A is -999, never read). Size M = 1000,
N = 1200: PolyBench's LARGE, its default.

Deviations:
- `alpha * B[i][j]` is computed once per (i, j) rather than once per k; the same
  value, since the k loop writes only rows above i.
- The two sizes are multiplied by the number of command-line words.

## `syrk`

Symmetric rank-k update on the lower triangle, `C = alpha A A^T + beta C`
(alpha = 1.5, beta = 1.2): row i is scaled by beta up to the diagonal, then for
each k, `C[i][j] += alpha * A[i][k] * A[j][k]` for `j <= i`. The data is
`init_array`'s. Size N = 1800, M = 1500, between LARGE (1200, 1000; 0.22 s in
Bend) and EXTRALARGE (2600, 2000; 2.8 s).

Deviations:
- `alpha * A[i][k]` is computed once per k rather than once per j; the same value.
- The two sizes are multiplied by the number of command-line words.

## `syr2k`

Symmetric rank-2k update on the lower triangle,
`C = alpha A B^T + alpha B A^T + beta C` (alpha = 1.5, beta = 1.2): row i is
scaled by beta up to the diagonal, then for each k,
`C[i][j] += A[j][k] * alpha * B[i][k] + B[j][k] * alpha * A[i][k]` for `j <= i`,
with the C's association. The data is `init_array`'s. Size N = 1200, M = 1000:
PolyBench's LARGE, its default.

Deviations:
- `A[i][k]` and `B[i][k]` are read once per k rather than once per j; the same
  values.
- The two sizes are multiplied by the number of command-line words.

## `trmm`

Triangular matrix multiply, `B = alpha A^T B` with A unit lower triangular
(alpha = 1.5): for each i and j, `B[i][j] += A[k][i] * B[k][j]` for k from
`i + 1` to `M - 1`, then `B[i][j] = alpha * B[i][j]`. The data is
`init_array`'s. Size M = 1000, N = 1200: PolyBench's LARGE, its default.

Deviations:
- `B[i][j]`'s sum accumulates in a local, in the same order, and is written once.
- `init_array` leaves A's upper triangle unset (the kernel never reads it); the
  port's array holds 0 there.
- The two sizes are multiplied by the number of command-line words.

## `2mm`

Two matrix products, `D = alpha A B C + beta D` (alpha = 1.5, beta = 1.2):
`tmp[i][j]` = the sum over k of `alpha * A[i][k] * B[k][j]`, then `D[i][j]` is
scaled by beta and adds `tmp[i][k] * C[k][j]` over k. The data is `init_array`'s.
Size NI, NJ, NK, NL = 800, 900, 1100, 1200: PolyBench's LARGE, its default.

Deviations:
- The sums accumulate in a local (from 0 for `tmp`, from `beta * D[i][j]` for D),
  in the same order, and are written once.
- The four sizes are multiplied by the number of command-line words.

## `3mm`

Three matrix products, `G = (A B)(C D)`: `E = A B`, `F = C D`, `G = E F`, each
entry summed over k from 0. The data is `init_array`'s. Size NI, NJ, NK, NL,
NM = 800, 900, 1000, 1100, 1200: PolyBench's LARGE, its default.

Deviations:
- The sums accumulate in a local from 0, in the same order, and are written once.
- The five sizes are multiplied by the number of command-line words.

## `atax`

`y = A^T (A x)`: for each row i, `tmp = sum over j of A[i][j] * x[j]` from 0,
then `y[j] = y[j] + A[i][j] * tmp` along the row. The data is `init_array`'s.
Size M = 7600, N = 8400, four times LARGE (1900, 2100) in each dimension: the
work is O(MN), one pass over a 256 MB matrix, and runs in 0.12 s; a larger
matrix would take 512 MB or more, so memory, not time, sets the size.

Deviations:
- `tmp[i]` accumulates in a local and is not kept as an array (only y is
  dumped); `y` starts from the zeros of a new array where the C writes them.
- The two sizes are multiplied by the number of command-line words.

## `bicg`

The BiCG sub-kernel, `s = A^T r` and `q = A p`: for each row i, along j,
`s[j] = s[j] + r[i] * A[i][j]` and `q[i] = q[i] + A[i][j] * p[j]`. The data is
`init_array`'s. PolyBench dumps s, then q. Size M = 7600, N = 8400, four times
LARGE in each dimension; as for `atax`, memory sets the size (0.09 s).

Deviations:
- `q[i]` accumulates in a local and is written once; `s` starts from the zeros of
  a new array where the C writes them.
- The two sizes are multiplied by the number of command-line words.

## `mvt`

Matrix-vector products with A and its transpose: `x1[i] += A[i][j] * y_1[j]`
and `x2[i] += A[j][i] * y_2[j]` over j. The data is `init_array`'s. PolyBench
dumps x1, then x2. Size N = 8000, twice EXTRALARGE (4000): the work is O(N^2),
two passes over a 256 MB matrix, and runs in 0.22 s; memory sets the size.

Deviations:
- `x1[i]` and `x2[i]` accumulate in locals, in the same order, and are written
  once. The transposed product is computed as `y_2[j] * A[j][i]`, the same value.
- The size is multiplied by the number of command-line words.

## `doitgen`

The multiresolution analysis kernel: for each (r, q),
`sum[p] = sum over s of A[r][q][s] * C4[s][p]` for every p, then
`A[r][q][p] = sum[p]`. The data is `init_array`'s. Size NR, NQ, NP = 250, 220,
270: PolyBench's EXTRALARGE (LARGE runs in 0.24 s in Bend).

Deviations:
- Each `sum[p]` accumulates in a local from 0, in the same order, and is written
  once into the `sum` array, which is then copied back as in the C.
- The three sizes are multiplied by the number of command-line words.

## `cholesky`

Cholesky decomposition in place: for each row i, the entries left of the diagonal
are reduced by the products of rows i and j and divided by `A[j][j]`, then the
diagonal is reduced by the squares of the row and replaced by its square root.
The matrix is `init_array`'s, the same as `lu`'s (a lower triangle times its
transpose). PolyBench dumps the lower triangle only. Size N = 1000, between
MEDIUM (400) and LARGE (2000, the default): as for `lu`, the O(N^3)
initialisation costs more than the kernel, and LARGE takes about 6 s in Bend.

Deviations:
- As `lu`: `init_array`'s B is summed per element in a local and kept as the
  matrix; an entry the kernel reduces over k accumulates in a local.

## `ludcmp`

LU decomposition (as `lu`, with the running value `w` in a local, as `ludcmp.c`
writes it), then `A x = b` by forward substitution (`y[i] = b[i] - sum of
A[i][j] y[j]`) and back substitution (`x[i] = (y[i] - sum of A[i][j] x[j]) /
A[i][i]`, from the last row up). The matrix is `init_array`'s, the same as `lu`'s;
`b[i] = (i + 1) / n / 2.0 + 4`. PolyBench dumps x. Size N = 1000, as `lu`.

Deviations:
- As `lu`: `init_array`'s B is summed per element in a local and kept as the
  matrix.
- `b`, `y` and `x` are one array, N apart; `x` and `y` start from its zeros.
- `init_array` computes `b[i]` in double (`/ 2.0 + 4`) and rounds it to float; the
  port does it in F32. Halving is exact and the sum is rounded once either way, so
  the values are the same.

## `durbin`

The Levinson-Durbin recursion for a Toeplitz system with `r[i] = N + 1 - i`: for
each k, `beta = (1 - alpha^2) beta`, `sum` = the sum over `i < k` of
`r[k - i - 1] y[i]`, `alpha = -(r[k] + sum) / beta`, then
`z[i] = y[i] + alpha y[k - i - 1]`, `y[i] = z[i]` and `y[k] = alpha`. Size
N = 40000, ten times EXTRALARGE (4000): the work is O(N^2) over vectors, and
EXTRALARGE runs in 0.01 s.

Deviations:
- `sum` accumulates in a local, as in the C.
- The size is multiplied by the number of command-line words.

## `trisolv`

Forward substitution with a lower triangular matrix:
`x[i] = (b[i] - sum over j < i of L[i][j] x[j]) / L[i][i]`, with `b[i] = i` and
`L[i][j] = (i + N - j + 1) * 2 / N`. Size N = 8000, twice EXTRALARGE (4000): the
work is O(N^2), half a pass over a 256 MB matrix, and runs in 0.05 s, far under
the suite's 0.5 s floor; memory sets the size (2N would take 1 GB).

Deviations:
- `x[i]`'s running value is a local, starting from `b[i]`, which is not kept as an
  array (its values are the indices).
- `init_array` leaves L's upper triangle and x's -999 to be overwritten or unread;
  the port's arrays hold 0 there.
- The size is multiplied by the number of command-line words.

## `gramschmidt`

QR decomposition by modified Gram-Schmidt: for each column k, `R[k][k]` is the
norm of A's column k, Q's column k is A's divided by it, and for every later
column j, `R[k][j] = Q[:,k] . A[:,j]` and `A[:,j] -= Q[:,k] R[k][j]`. The data is
`init_array`'s. PolyBench dumps R, then Q. Size M = 1000, N = 1200: PolyBench's
LARGE, its default.

Deviations:
- The norms and `R[k][j]` accumulate in locals from 0, in the same order, and are
  written once; R and Q start from the zeros of new arrays where the C writes
  them.
- The two sizes are multiplied by the number of command-line words.

## `jacobi-1d`

The 1-D Jacobi stencil over two vectors: `B[i] = 0.33333 * (A[i-1] + A[i] +
A[i+1])` for the inner points, then A from B the same way, TSTEPS times, on
`init_array`'s data. Size N = 40000 and TSTEPS = 40000: the work is O(N TSTEPS)
and EXTRALARGE (4000, 1000) runs in a few milliseconds.

Deviations:
- `jacobi-1d.c` writes the constant as `0.33333`, without the `SCALAR_VAL` that
  every other PolyBench constant has, so its float build multiplies in double and
  rounds to float. Bend has no double: the port multiplies by the F32 0.33333.
  `expected.txt` is from `reference/c/jacobi-1d-f32.c`, PolyBench's `jacobi-1d.c`
  with those two literals written `SCALAR_VAL(0.33333)` and nothing else changed;
  the unchanged kernel prints a different hash.
- A sweep carries the three-point window in locals and reads one new point per
  cell; the values read are the same.
- Both sizes are multiplied by the number of command-line words.

## `jacobi-2d`

The 2-D Jacobi 5-point stencil over two grids: `B[i][j] = 0.2 * (A[i][j] +
A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])` for the inner points, summed in
that order, then A from B the same way, TSTEPS times, on `init_array`'s data.
Size N = 1300, TSTEPS = 500: PolyBench's LARGE, its default.

Deviations:
- A sweep carries a row's centre and left points in locals and reads three new
  points per cell; the values read are the same.
- Both sizes are multiplied by the number of command-line words.

## `fdtd-2d`

The 2-D finite-difference time-domain kernel over the fields ex, ey and hz: each
step sets ey's first row to `_fict_[t]`, then updates ey from hz's vertical
differences, ex from hz's horizontal differences, and hz from both. The data is
`init_array`'s. PolyBench dumps ex, ey and hz. Size NX = 1000, NY = 1200,
TMAX = 500: PolyBench's LARGE, its default.

Deviations:
- `_fict_[t]` is `(DATA_TYPE) t`, computed at its use rather than kept in an
  array; the same value.
- The three sizes are multiplied by the number of command-line words.

## `heat-3d`

The 3-D heat equation stencil over two grids: for the inner points,
`B = 0.125 (A[i+1] - 2 A + A[i-1]) + 0.125 (A[j+1] - 2 A + A[j-1]) +
0.125 (A[k+1] - 2 A + A[k-1]) + A`, in the C's order, then A from B the same way,
TSTEPS times. The data is `init_array`'s. Size N = 120, TSTEPS = 500:
PolyBench's LARGE, its default.

Deviations:
- A sweep carries `A[k-1]` and `A[k]` in locals and reads five new points per
  cell; the values read are the same.
- Both sizes are multiplied by the number of command-line words.

## `nussinov`

Nussinov's RNA folding dynamic program on PolyBench's integer table (`int` is its
default type for this kernel): for i from the last base down and `j > i`,
`table[i][j]` is the max of `table[i][j-1]`, `table[i+1][j]`,
`table[i+1][j-1]` (plus 1 when bases i and j match and `i < j - 1`) and
`table[i][k] + table[k+1][j]` for `i < k < j`. The sequence is
`seq[i] = (i + 1) % 4`. PolyBench dumps the upper triangle (`j >= i`). Size
N = 2500: PolyBench's LARGE, its default.

Deviations:
- Values are `U32` (PolyBench: `int`); they stay below N, so the maxima are the
  same. The reference is built without a `DATA_TYPE` flag, so as `int`, and
  hashes the values themselves.
- The running max is a local, written once per cell.
- `seq[i]` is computed at its use (`(i + 1) % 4`) rather than kept in an array of
  `char`; the same values.
- The size is multiplied by the number of command-line words.

## `deriche`

Deriche's recursive edge-detection filter (alpha = 0.25): a causal and an
anticausal second-order recursive filter along every row, their sum, then the
same two filters down every column of that sum, and their sum again. The
coefficients come from `expf` and `powf` of alpha. The image is `init_array`'s,
`((313 i + 991 j) % 65536) / 65535`. Size W = 7680, H = 4320: PolyBench's
EXTRALARGE (LARGE runs in 0.13 s in Bend); four 128 MB arrays.

Deviations:
- `c1` and `c2` are 1 and kept as a multiplication by 1.0, as in the C.
- Bend's `F32.exp` and `F32.pow` compile to C's double `exp` and `pow` rounded
  to float, where the reference calls `expf` and `powf`; the coefficients come out
  the same (the outputs match).
- The two sizes are multiplied by the number of command-line words.

## `adi`

Alternating direction implicit solver for the 2-D heat equation: each step solves
a tridiagonal system down every column of u into v (forward elimination into p
and q, then back substitution), then along every row of v into u, with `adi.c`'s
coefficients (from DX = DY = 1/N, DT = 1/TSTEPS) and operation order. The grid
is `init_array`'s, `u[i][j] = (i + N - j) / N`. Size N = 1000, TSTEPS = 100:
LARGE's N with a fifth of its steps (LARGE takes about 5.5 s in Bend).

Deviations:
- The elimination's previous `p` and `q` and the substitution's previous value
  ride in locals as well as being written to p, q and the grid; its denominator
  `a * p[j-1] + b`, which the C computes twice, is computed once; the same value.
- One sweep function serves both directions: the column sweep reads u and writes
  v, the row sweep reads v and writes u, each with its own coefficients.
- Both sizes are multiplied by the number of command-line words.
