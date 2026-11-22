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
| `cd` | 15 x CD(250 aircraft, 200 frames) | `10830` | 0.87 s | 0.62 s |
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

## cd

Titzer and Vitek's aircraft collision detector (CD_x, by way of WebKit's JetStream). 250
aircraft fly 200 frames: aircraft i and i+1 sit at x = time, y = 3i plus twice the cosine
or the sine of the time. Each frame, the detector records each aircraft's motion since the
last frame in a red-black tree keyed by callsign, draws each motion onto a voxel map (a
red-black tree keyed by the voxel of side 2, filled by a recursive flood over the
neighbouring voxels the motion crosses), and tests every pair of motions that share a
voxel for an approach closer than 1 unit. `cd(250)` answers the total number of
collisions, which AWFY verifies as 10830. AWFY runs it with 250 inner iterations, which
is a problem size: one `cd(250)`. Here `cd(250)` runs 15 times (`15n * length(IO.args)`).

State: every tree is a value of one functional red-black tree type `RB`, with keys
`CallSign{U32} | Voxel{x, y}` and values `VNull | VTrue | VPos{V3} | VMotions{Motions}`
(tags standing in for the reference's dynamically typed keys and values). The
detector's state (callsign to position) is threaded from frame to frame beside the
collision total; inside a frame, the frame's `seen` tree, the voxel map and each
motion's own `seen` tree are threaded through the calls (the flood returns the voxel map
and the `seen` tree together). A `som.Vector` of motions is a cons list `Motions`; the
frame and the collisions are Base `List`s. Deviations:
- Single precision. Every number is `F32` (the reference: doubles), each operation in
  single precision in the reference's order (`cos` and `sin` taken in double and
  rounded, as `Math.fround(Math.cos(t))`). A copy of `cd.js` that rounds every operation
  with `Math.fround` gives the double version's counts at all seven sizes AWFY verifies
  (2, 10, 100, 200, 250, 500, 1000 aircraft: 42, 390, 4305, 8655, 10830, 14484, 14484),
  and the Bend port prints the same seven; the result is AWFY's, but intermediate values
  (collision positions, voxel bounds) are single precision.
- Insertion is the functional one (Okasaki): walk down, add a red node, rebuild the path,
  rotate a red-red pair away at each black node on the way up. The reference inserts
  CLRS-style into a tree with parent pointers and fixes up in place. Both give valid
  red-black trees with the same in-order keys, but the shapes can differ, and with them
  the nodes a later walk visits.
- `forEach` is an in-order recursion (the reference: `successor()` through parent
  pointers); `get` hands the tree back beside the value, rebuilding the path it walked;
  the removal pass walks a shared copy of the state (`+state`), looking each key up in
  the frame's `seen` tree.
- `putIntoMap` is one walk that inserts a new vector or appends to the existing one (the
  reference: a `get`, then a `put` when the voxel is new, and an append in place).
- `RedBlackTree.remove` is never reached: every aircraft is in every frame, so the list of
  aircraft to remove is always empty. The port builds that list as the reference does;
  where the reference would call `remove` it rebuilds the tree from its other entries.
  That code never runs, and it is not the reference's deletion algorithm.
- `compareNumbers`' ordering of NaN is left out: no key is NaN.
- The `&&` and `||` chains of `isInVoxel` and of `findIntersection`'s bounds test evaluate
  all their operands; they are pure, so the result is the same, but some comparisons run
  that JavaScript skips.
- A vector's motions are appended at the end of a list (time proportional to its length;
  the vectors hold a few motions); the frame's motions are gathered in reverse and
  reversed once; collisions are consed, so they come out in reverse order, and counted
  with `List.length`.
- The simulator's `Vector` of `CallSign` objects is not built: aircraft i's callsign is
  the number i.
- A voxel's eight neighbours are x +- 2 and y +- 2 (the reference adds a `Vector2D` whose
  other component is 0: the same values).

Expected output: AWFY's verification value (10830), confirmed with the JavaScript
reference (`node check.js cd 15 250` verifies) and with the single-precision copy.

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
