# SciMark 2.0 in Bend

Ports of the five kernels of NIST's SciMark 2.0
(https://math.nist.gov/scimark2/), from its ANSI C version, `scimark2_1c.zip`
(see `ORIGIN.md`): an FFT, successive over-relaxation on a grid, Monte Carlo
integration, a sparse matrix-vector product and a dense LU factorisation with
partial pivoting. SciMark is in the public domain (`LICENSES/scimark-public-domain`),
so its C files are copied into `reference/scimark2/`, unchanged apart from a
header.

The ports are sequential, as SciMark is. Each runs one kernel at SciMark's
default ("small") size for a fixed number of cycles and prints a check of its
result. Run with no arguments:

    bun <bend2>/bend2/main.ts scimark/fft/main.bend -o x.c
    cc -std=c11 -O3 -w x.c -o x -lpthread -lm
    ./x +RTS --threads 1 --gpu off -RTS

The cycle count is multiplied by the number of command-line words (1 with no
arguments), as in `perceus/`, so that no compiler sees a literal count and
folds the work.

| port | SciMark kernel | size (SciMark default; LARGE) | cycles (no arguments) | prints | Bend, 1 thread | float C |
|---|---|---|---:|---|---:|---:|
| `fft` | `FFT.c` | N = 1024 complex (LARGE: 2^20) | 80,000 forward + inverse pairs | a hash of the 2048 values | 0.98 s | 0.90 s |
| `sor` | `SOR.c` | 100 x 100, omega = 1.25 (LARGE: 1000 x 1000) | 64,000 sweeps | a hash of the 10,000 cells | 1.02 s | 0.93 s |
| `monte-carlo` | `MonteCarlo.c` | (no size) | 500,000,000 samples | the count, pi with 6 decimals, pi's bits | 0.66 s | 1.24 s |
| `sparse-matmult` | `SparseCompRow.c` | N = 1000, nz = 5000 (LARGE: 100,000, 1,000,000) | 600,000 products | a hash of y's 1000 values | 1.00 s | 0.93 s |
| `lu` | `LU.c` | 100 x 100 (LARGE: 1000 x 1000) | 8000 copies and factorisations | a hash of the factors and one of the pivots | 0.94 s | 0.20 s |

Times: one M4, the Bend program at one thread on bendlang/bend main 7ac3ae51 (median
user time of five runs), and `reference/float/driver.c` (`cc -std=c11 -O3
-ffp-contract=off`), user time of one run.

## Output and expected outputs

SciMark prints Mflops, a rate, not a result. The ports print the result of
the last cycle: an array as one line `<name> <count> <hash>`, where `hash` is
`h = h * 31 + bits` (32-bit, wrapping) over the values in order, `bits` being
an F32's IEEE bits or an index's value, as in `polybench/`; this checks every
value exactly.

`expected.txt` is the output of SciMark's own kernels in `float`:
`reference/float/` holds SciMark's kernel files with every `double` a `float`,
and `driver.c`, written for this repository, sets up each kernel's data as
SciMark's `kernel.c` does, runs it for the port's cycle count and prints the
port's lines. Build and run (in `reference/float/`):

    cc -std=c11 -O3 -ffp-contract=off *.c -lm -o driver
    ./driver fft      # sor, monte-carlo, sparse-matmult, lu

`-ffp-contract=off` keeps clang from fusing a multiply and an add into one
rounding, which Bend's emitted C does not do either (`#pragma clang fp
contract(off)`); `-ffast-math` is not used. The ports do the same
floating-point operations in the same order as the float C, and every port's
output is the float C's, bit for bit.

## Deviations shared by every port

- Values are `F32`: Bend has no 64-bit float. SciMark computes in `double`; the
  reference is SciMark's C in `float` (above). The results differ from
  SciMark's in double; nothing SciMark prints is a result, so there is no
  double output to compare with.
- A fixed number of cycles instead of SciMark's timing: `kernel.c` doubles the
  cycle count until a run takes 2 s (`RESOLUTION_DEFAULT`) and prints Mflops.
  The ports run the count in the table (times the number of command-line
  words) and print the result instead. Each count makes the Bend port run for
  0.6 to 1 s at one thread.
- One kernel per program. `scimark2.c` runs the five in a row from one
  generator seeded with 101010 (`RANDOM_SEED`), each kernel drawing its data
  where the previous one stopped. Each port seeds its own generator with
  101010 and first throws away the draws that the kernels before it make at
  the default sizes (FFT 2048, SOR 10,000, sparse 1000 + 5000), so it gets the
  data that kernel gets in `scimark2`. Monte Carlo has its own generator,
  seeded with 113, in SciMark too.
- `Random.c`'s generator is ported as SciMark has it (17 seeds, two indices
  counting down mod 17, k = m[i] - m[j] plus 2^31 - 1 if negative); the 17
  seeds are an `Array<U32>` of 32 slots. The draw is `dm1 * (float) k` with
  `dm1 = 1.0f / (float) m1`: in float, `(float) m1` rounds to 2^31, so
  `dm1` is exactly 2^-31, and a draw can round up to 1.0 (in double it is
  always below 1). Only the range [0, 1) generator of `new_Random_seed` is
  ported; SciMark never uses `new_Random`'s ranged one.
- A matrix is one Bend `Array<F32>` with row stride n, in a power-of-two array
  (`RandomMatrix` allocates rows separately); SciMark's random matrices are
  filled row after row, as the flat array is.
- SciMark's `Stopwatch` and the Mflops counts (`*_num_flops`) are not ported.

## `fft`

`FFT_transform` and `FFT_inverse` on `RandomVector(2N)`: N = 1024 complex
numbers, real and imaginary parts interleaved in 2048 values. The transform
is radix 2, decimation in time: Goldrader's bit reversal, then log2 N = 10
rounds; round `bit` has `dual = 2^bit`, computes `theta = 2 * direction * pi
/ (2 * dual)`, `s = sin(theta)`, `t = sin(theta / 2)`, `s2 = 2 t^2`, does the
butterflies of twiddle factor 1 (`a = 0`) and then, for `a = 1 .. dual - 1`,
advances the twiddle factor by the recurrence `w = w - s * (i w) - s2 * w` and
does the butterflies of `a`. The inverse has direction +1 and divides every
value by N. A cycle is one forward and one inverse transform, so the data
stays near the start (in float the error of each pair accumulates).

Prints `x 2048 <hash>`.

Deviations:
- `sin` is Bend's `F32.sin`, which computes `sin` of the float in double and
  rounds the result to float. The float C computes `(float) sin(x)` too
  (`SIN` in `reference/float/FFT.c`). With `sinf` instead the
  float C prints the same hash: the 40 sines it takes (20 per direction)
  round alike.
- `pi` is `3.1415926535897932` (the C's `PI`) rounded to F32, as the C's
  `PI` written as a float literal is.
- The bit reversal's `while (k <= j)` loop counts down a fuel of log2 N = 10
  rounds (k halves from N/2, and the loop stops before it reaches 0).
- The pair exchange of the bit reversal reads one value and exchanges it with
  `Array.swap` where the C reads both into temporaries; the same moves.

## `sor`

`SOR_execute(N, N, 1.25, G, cycles)` on `RandomMatrix(100, 100)`: each sweep
updates every inner cell of the 100 x 100 grid in place, row by row,
`G[i][j] = omega_over_four * (G[i-1][j] + G[i+1][j] + G[i][j-1] + G[i][j+1])
+ one_minus_omega * G[i][j]`, with `omega_over_four = 1.25 * 0.25` and
`one_minus_omega = 1 - 1.25`, the four neighbours summed in that order. The
cells above and to the left hold this sweep's values. The border never
changes.

Prints `G 10000 <hash>`, the hash over the whole grid in row order.

Deviations:
- A row carries the cell to the left (this sweep's) and the cell itself in
  locals and reads the cells above, below and to the right, where the C reads
  all four neighbours and the cell from memory. The values read are the same.

Note: in F32 the grid does not settle to a fixed point but, by sweep 8000,
into a cycle of 24 sweeps (the state after sweep 60,000 recurs after sweep
60,024; 8000 and 128,000 sweeps print the same hash). Every sweep is still
computed, and the output depends on the sweep count mod 24.

## `monte-carlo`

`MonteCarlo_integrate(n)`: a fresh generator seeded with 113, n samples of
two draws x and y (in that order), `under_curve` counting
`x*x + y*y <= 1.0`; the result is `((float) under_curve / n) * 4.0`.

Prints `samples <n>`, `pi <estimate>` with six decimals (the F32 value times
10^6 plus 0.5, floored, in F32, as `clbg/spectral-norm` prints) and
`bits <the estimate's F32 bits>`.

Deviations:
- In float the draws are multiples of 2^-31 rounded to 24 bits, so the points
  are not the ones SciMark's double draws. The estimate is 3.141608, pi
  plus 1.5e-5, where one standard deviation of sampling is 7e-5.
- The sample count is a C `int` in SciMark (a `U32` in the port), so at most
  four command-line words keep it below 2^31.

## `sparse-matmult`

`SparseCompRow_matmult(N, y, val, row, col, x, cycles)`: N = 1000 rows of
nz / N = 5 values; row r's values are in columns `i * step` for `i < 5`,
`step = max(r / 5, 1)` (the C's set-up in `kernel_measureSparseMatMult`), so
the first rows hold columns 0 to 4 and later rows spread out up to the
diagonal. x is `RandomVector(N)` and the values `RandomVector(5000)`, drawn in
that order. Each cycle computes `y[r] = sum of x[col[i]] * val[i]` over row
r's values, from 0, in order, for every r, overwriting y: every cycle computes
the same y.

Prints `y 1000 <hash>`.

Deviations:
- The set-up carries `row[r]` in a local instead of reading it back from the
  array it just wrote; the same values.
- The five arrays of the product (x, the values, the columns, the row starts,
  y) travel in one record with the running sum.

## `lu`

`LU_factor(N, N, lu, pivot)` after `Array2D_double_copy(N, N, lu, A)`, on
`RandomMatrix(100, 100)`, as in `kernel_measureLU`: for each column j, the
pivot row jp is the first row at or below j with the largest `|lu[i][j]|`
(strictly larger replaces); `pivot[j] = jp`; the factorisation stops if that
value is 0; rows j and jp are swapped; the column below the diagonal is
multiplied by `recp = 1.0 / lu[j][j]`; then every row ii below j gets
`lu[ii][jj] -= lu[ii][j] * lu[j][jj]` for jj right of j.

Prints `lu 10000 <hash>` over the factored matrix, row by row in the order
of the rows after the swaps (`lu[0][0..99]`, `lu[1][0..99]`, ...), and
`pivot 100 <hash>` over the pivot indices.

Deviations:
- The rows are swapped as `LU.c` swaps them, by exchanging two entries of a
  row table (C: the row pointers of `double **`); the matrix is one flat
  array, and row i of the matrix is row `p[i]` of the array. The exchange is
  done also when jp = j (C: only when jp != j), where it changes nothing.
- The copy is `Array.clone` of the original matrix, with the row table reset
  to the identity. The C copies `A[i]` into `lu[i]` through the row pointers
  that the last factorisation left permuted; either way lu starts as A, row
  for row.
- The zero-pivot test reads `t = |lu[jp][j]|`, which is 0 exactly when
  `lu[jp][j]` is. It never fires on SciMark's random matrix.
