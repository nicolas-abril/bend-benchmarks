# Are We Fast Yet in Bend

Ports of the Are We Fast Yet benchmarks (AWFY; Marr, Daloze, Mössenböck, DLS 2016;
https://github.com/smarr/are-we-fast-yet at f35aed0a61, see `ORIGIN.md`). AWFY ports one
set of object-oriented programs to many languages under a common set of rules
(`docs/guidelines.md` and `docs/core-language.md` upstream): the same algorithm, the
same data structures, objects with fields, closures, fixed-size arrays, AWFY's own
collection library (`som.js`: `Vector`, `Dictionary`, `Set`, `Random`) rather than the
language's, no built-in hash tables. Each port here follows the JavaScript version (the
closest to a functional language among AWFY's, which has no OCaml or Haskell port).

Bend is pure: nothing is mutated in place except an `Array`, which has one owner. So
every object's mutable fields are threaded through the computation, and the section of
each program says how. The rules followed throughout:

- An object becomes a record (`type ... is Data`). Objects that point at each other and
  are updated through those pointers (Richards' tasks and packets) become records in an
  `Array` indexed by an object id, with ids for pointers; objects that are only ever
  rebuilt (Bounce's balls) become plain values in a `List`.
- A `while` loop with no structural bound (Richards' scheduler) is a recursive def
  marked `@unsafe`, the shape of the reference; a counted loop is structural recursion
  on a `Nat`.
- A `match` in Bend inspects a parameter, never a computed value, so a test on a
  computed value, or a destructuring of a returned pair, is a call to a small helper
  def. That costs nothing at run time (the compiler inlines it or makes it a jump) but
  explains the many small defs.
- Integers are `U32`; a signed value is a `U32` in two's complement, with a sign test
  where the reference compares with 0.

Each program checks its own result the way AWFY's harness does (`verifyResult` against
the value built into the benchmark), and prints that result; a result that fails the
check prints `incorrect result:` before it. AWFY's harness runs `innerBenchmarkLoop(n)`
(n "inner iterations") once per measured iteration; for most benchmarks n is just a
repeat count, and the Bend programs repeat the benchmark a fixed number of times,
multiplied by the length of `IO.args` (1 with no arguments), so that no compiler sees a
literal count. Run them with no arguments. The repeat counts were chosen for about one
second at one thread on an M4; AWFY's own `rebench.conf` uses the counts quoted per
program.

`reference/javascript/check.js` runs a JavaScript reference the same way (node 26 here):
`node check.js bounce 36000`. Times below are one M4 core, Bend at
`+RTS --threads 1 --gpu off -RTS`, built with `cc -std=c11 -O3`.

| program | size (no arguments) | prints | Bend, 1 thread | node |
|---|---|---|---:|---:|
| `bounce` | 36,000 x Bounce (100 balls, 50 steps) | `1331` | 0.90 s | 0.37 s |
| `richards` | 1,000 x Richards (idler count 10,000) | `queuePacketCount 23246, holdCount 9297` | 0.73 s | 0.60 s |

## bounce

100 balls, placed and launched by AWFY's `Random` (seed 74755, `seed * 1309 + 13849 &
65535`), move 50 steps in a 500 x 500 box; a ball past a wall is put back on it with
its velocity turned. `benchmark()` answers the number of bounces, verified as 1331.
AWFY runs it with 1500 inner iterations; here 36,000 (`36000n * length(IO.args)`).

State: a `Ball{x, y, xv, yv}` record per ball, in a `List<Ball>` that each step
rebuilds (the reference updates an `Array` of objects in place); the bounce count is
threaded beside the list. Deviations:
- Positions and velocities are `U32` in two's complement; `x < 0` is a sign-bit test and
  `x > 500` a test that the sign bit is clear and `x` is above 500. `Math.abs` is a sign
  test and a negation.
- The reference iterates a fixed-size `Array` with `for ... of`; here a non-tail
  recursion over a `List` rebuilds each node (allocation where the reference writes
  fields). The balls are independent, so the order of the walk does not matter, and it
  is the reference's anyway.
- `Ball.bounce`'s four `if`s are two calls of one per-axis helper; same tests in the
  same order, same result.

Expected output: AWFY's `verifyResult` (`1331`), confirmed with the JavaScript
reference (`node check.js bounce 36000`: `benchmark() = 1331`).

## richards

Martin Richards' simulation of an operating-system task dispatcher: an idler, a
worker, two handlers and two devices exchange eight packets under a priority scheduler
until the idler has run 10,000 times. `benchmark()` answers `queuePacketCount == 23246
&& holdCount == 9297`; the port prints the two counts. AWFY runs it with 100 inner
iterations; here 1,000 (`1000n * length(IO.args)`).

State: the six task control blocks are `Task` records in an `Array<Task>` indexed by
task id (which is also the reference's `taskTable` index), the eight packets `Packet`
records in an `Array<Packet>` indexed by packet id (in creation order), and each
packet's four data words sit in one `Array<U32>` at `4 * id`. Every pointer of the
reference (a task's `link` and `input`, a packet's `link`, a handler's queues, a
device's pending packet) is a nullable id, `Ref`. A task's private data record (`Rec`:
idle, worker, handler or device) is a field of its `Task` and also chooses its
function, where the reference stores a closure. The scheduler's counters and
`currentTaskIdentity` are a record `S` beside the three arrays; `currentTask` is passed
along as the id each operation answers. Deviations:
- Each field write of the reference is a read and a write of the record in its array
  (`Array.get`, then `Array.set` of the rebuilt record); where one operation writes
  several fields of a record they are one rebuild.
- `findTask`'s `throw` on a missing task and `queuePacket`'s `NO_TASK` test are left
  out: all six tasks exist from the start, so neither can fire.
- The scheduler loop, `append`'s queue walk and the task functions (which call back
  into `queuePacket`, `release` and the scheduler's other methods, and those into
  `append`) are `@unsafe` defs: the reference's `while` loops have no structural bound.
- `IdleTaskDataRecord.control /= 2` and `(control / 2) ^ 53256` are a shift right by
  one (the JavaScript divides an even number, or truncates through `^`).
- Tracing (`TRACING = false` in the reference) is left out.

Expected output: AWFY's verification values (23246, 9297). The JavaScript reference
is not copied (see `ORIGIN.md`); with `richards.js` fetched next to `check.js`,
`node check.js richards 1000` verifies.
