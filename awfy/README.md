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
  `Array` indexed by an object id, with ids for pointers; an array of objects updated
  in place (Bounce's balls) is an `Array` of records, each read, rebuilt and written
  back in its cell; objects that are only ever rebuilt (NBody's bodies) become plain
  values in a `List`, and lists that are never modified (List's elements) are shared
  values.
- A `while` loop with no structural bound (Richards' scheduler) is a recursive def
  marked `@unsafe`, the shape of the reference, and so are methods that call each other
  (DeltaBlue's planner, Permute's recursion and loop); a counted loop is structural
  recursion on a `Nat`.
- A `match` in Bend inspects a parameter, never a computed value, so a test on a
  computed value, or a destructuring of a returned pair, is a call to a small helper
  def; hence the many small defs.
- Integers are `U32`; a signed value is a `U32` in two's complement, with a sign test
  where the reference compares with 0.
- Bend's only float is `F32`. CD, Mandelbrot and NBody compute in single precision, each
  operation the reference's in its order; each section says what that does to the
  result (CD still verifies; Mandelbrot and NBody print the single-precision answer, which
  a `Math.fround` copy of the reference reproduces).
- An `Array` has a power-of-two number of cells; where the reference allocates 5000 or 6
  cells, the port allocates 8192 or 8 and uses the same ones.

Each program checks its own result the way AWFY's harness does (`verifyResult` against
the value built into the benchmark), and prints that result; a result that fails the
check prints `incorrect result:` before it. AWFY's harness runs `innerBenchmarkLoop(n)`
(n "inner iterations") once per measured iteration; for most benchmarks n is just a
repeat count, and the Bend programs repeat the benchmark a fixed number of times,
multiplied by the length of `IO.args` (1 with no arguments), so that no compiler sees a
literal count. Run them with no arguments. The repeat counts were chosen for about one
second at one thread on an M4; AWFY's own `rebench.conf` uses the counts quoted per
program.

`core.txt` lists the six programs of the core set: the five macro benchmarks and Bounce.
The other eight micro benchmarks are below them, not in core.

`reference/javascript/check.js` runs a JavaScript reference the same way (node 26 here):
`node check.js bounce 36000`. Times below are one M4 core, Bend at
`+RTS --threads 1 --gpu off -RTS`, built with `cc -std=c11 -O3`.

| program | core | size (no arguments) | prints | Bend, 1 thread | node |
|---|---|---|---|---:|---:|
| `bounce` | yes | 36,000 x Bounce (100 balls, 50 steps) | `1331` | 0.34 s | 0.37 s |
| `cd` | yes | 15 x CD(250 aircraft, 200 frames) | `10830` | 0.87 s | 0.62 s |
| `deltablue` | yes | 25 x DeltaBlue(n = 12,000) | `chainTest and projectionTest(12000): 24100 checks passed, checksum 755943125` | 0.98 s | 0.49 s |
| `havlak` | yes | 15 x Havlak(1500 dummy loops; 5213 blocks) | `loops 6102, basic blocks 5213` | 0.97 s | 0.78 s |
| `json` | yes | 2,000 x Json (25,820-character document) | `head is an object, operations an array of 156` | 0.21 s | 0.53 s |
| `richards` | yes | 1,000 x Richards (idler count 10,000) | `queuePacketCount 23246, holdCount 9297` | 0.73 s | 0.60 s |
| `list` | no | 16,000 x List | `10` | 0.91 s | 0.42 s |
| `mandelbrot` | no | 50 x Mandelbrot(500) | `18` (F32; AWFY's double: 191) | 0.98 s | 1.05 s |
| `nbody` | no | 30 x NBody(250,000 steps) | `-0.16909051` (F32; AWFY's double: -0.1690859889909308) | 0.94 s | 0.37 s |
| `permute` | no | 50,000 x Permute | `8660` | 0.95 s | 1.77 s |
| `queens` | no | 60,000 x Queens (10 searches) | `true` | 0.68 s | 1.78 s |
| `sieve` | no | 150,000 x Sieve(5000) | `669` | 0.98 s | 2.06 s |
| `storage` | no | 15,000 x Storage (depth 7) | `5461` | 0.85 s | 0.76 s |
| `towers` | no | 20,000 x Towers (13 disks) | `8191` | 0.75 s | 1.03 s |

The node column is the same repeat count through `check.js` (for `richards` and
`deltablue`, with the file fetched from upstream). Several times were taken while other
jobs ran on the machine; treat them as within 10-20%.

## bounce

100 balls, placed and launched by AWFY's `Random` (seed 74755, `seed * 1309 + 13849 &
65535`), move 50 steps in a 500 x 500 box; a ball past a wall is put back on it with
its velocity turned. `benchmark()` answers the number of bounces, verified as 1331.
AWFY runs it with 1500 inner iterations; here 36,000 (`36000n * length(IO.args)`).

State: a `Ball{x, y, xv, yv}` record per ball, in an `Array<Ball>` of 128 cells, the
first 100 used (the reference's `new Array(100)` of `Ball` objects); each step walks
the cells in order, reads a ball, bounces it and writes the new record back in its
cell; the bounce count is threaded beside the array. Deviations:
- Positions and velocities are `U32` in two's complement; `x < 0` is a sign-bit test and
  `x > 500` a test that the sign bit is clear and `x` is above 500. `Math.abs` is a sign
  test and a negation.
- A bounce makes a new `Ball` record and writes it into the ball's cell, where the
  reference writes the object's fields.
- `Ball.bounce`'s four `if`s are two calls of one per-axis helper; same tests in the
  same order, same result.

The first port (in git at 0f2282b) kept the balls in a `List<Ball>` that each
step rebuilt by a non-tail recursion: 0.75 s on bendlang/bend main 7b935ffd against the
array's 0.34 s (a cluster mini, M4, median of 5; 19.9G against 8.6G instructions; the
JavaScript reference under bun 0.41 s, under node 26 locally 0.37 s). It is not kept: it
measured the same work with more allocation. On nicolas-abril/bend `opt/integration`
(9bce56e6) both run in milliseconds, since #2180 hoists `benchmark()` out of the repeat
loop.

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

## deltablue

DeltaBlue, John Maloney's incremental constraint solver (Freeman-Benson and Maloney,
CACM, January 1990). `innerBenchmarkLoop(n)` runs two tests:
- `chainTest(n)`: n required equality constraints chain `vars[0]` to `vars[n]`, with a
  strong-default stay on `vars[n]` and a preferred edit on `vars[0]`; the edit's plan is
  extracted and run 100 times, and `vars[n]` must follow `vars[0]`.
- `projectionTest(n)`: n required scale constraints `dst = src * scale + offset`, each
  `src` with a default stay, then four `Planner.change` calls (`src` to 17, `dst` to
  1050, `scale` to 5, `offset` to 2000), checking `dst`, then `src`, then every `dst`
  after each of the last two changes.

The reference throws on a failed check. The port counts the checks that pass (100 + 2n
of them) and sums the values it checked, and prints both. AWFY runs it with 12,000 inner
iterations, which is the problem size n. Here n = 12,000, run `25n * length(IO.args)`
times.

State: the variables are `Var` records in an `Array<Var>` indexed by id, in the order the
reference creates them (in `projectionTest`: scale 0, offset 1, `src` i at 2i and `dst` i
at 2i + 1). The constraints are records in an `Array<Con>` indexed by an id the planner
hands out in construction order, and every pointer is an id. Each constraint class is a
constructor of `Con` (`Edit`, `Stay`, `Equal`, `Scale`). A strength is the index of its
symbol (0 absoluteStrongest ... 7 absoluteWeakest), whose arithmetic value grows with
the index, so stronger is smaller. The planner's current mark, the next constraint id
and an `ok` flag (in place of the reference's throws) form a record `P` beside the two
arrays. Deviations:
- A variable's constraint `Vector` is a list of ids kept newest first, so an append is
  one cons (the reference's is one store); every walk over it recurses into the tail
  before the head, so constraints are visited in the order they were added, as `forEach`
  visits them. `remove` filters every occurrence, as `Vector.remove` does.
- `todo` in `makePlan`, `addPropagate` and `removePropagateFrom` is a FIFO queue of two
  lists in place of a `Vector` with `removeFirst`; each operation is amortised O(1), as
  the reference's is.
- Each field write of the reference is an `Array.get` and an `Array.set` of the rebuilt
  record; `chooseMethod` writes the constraint once.
- `Strength.of`: the reference looks each strength up in an `IdentityDictionary` when a
  constraint is built; here a strength is its index, with no lookup.
- "Cycle encountered", "Could not satisfy a required constraint", the failed checks, and
  a sort that would throw (next item) clear the `ok` flag instead of throwing; a run where
  it is cleared prints `incorrect result:`. None happens.
- `Vector.sort` in `removePropagateFrom` calls `swap`, which throws "Not Implemented",
  whenever a list needs reordering. Every unsatisfied list in this run has at most one
  constraint (checked on the reference: 5 lists, sizes 0 and 1), so the port leaves the
  list as it is and clears `ok` for a list of two or more.
- `ScaleConstraint`'s backward `(v2 - offset) / scale` is `U32` division. All 11 such
  divisions in this run are exact and on non-negative values (checked on the reference).
  Values are `U32`; nothing goes negative.
- Kept short circuits: `recalculate` reads the scale's and the offset's stay flags only
  while the conjunction is still true, and `addConstraintsConsumingTo` reads a constraint
  only when it is not the determining one, as the reference's `&&` does.
- Both arrays are allocated up front at the smallest power of two that holds every
  variable and constraint the test creates (at most 2n + 4 constraints); constraints the
  reference would leave to the garbage collector keep their slots.
- `incrementalAdd`, `satisfy`, `addPropagate`, `incrementalRemove`,
  `removePropagateFrom`, `makePlan`, `change` and the constraint life cycle call one
  another, and their loops are `while` loops in the reference, so they are `@unsafe`.
  The plan's `execute`, the 100 and 10 repetitions and the walks over a variable's
  constraints are structural.

Expected output: the 100 + 2n checks (24,100) and their checksum (755,943,125) come from
the JavaScript reference with prints added at its check sites in a scratch copy
(`deltablue.js` is not copied here, see `ORIGIN.md`); they also match the closed-form
sums. A debug build of the port draws as many new marks as the reference (29, 314 and
36,014 at n = 5, 100 and 12,000), so it does the same planning work. With
`deltablue.js` fetched next to `check.js`, `node check.js deltablue 25 12000` verifies.

## havlak

Havlak's loop recognition (Robert Hundt's "Loop Recognition in C++/Java/Go/Scala"
benchmark, by way of AWFY's SOM and Java versions). `LoopTesterApp.main(1500, 50, 10, 10,
5)` builds a small control-flow graph and finds its loops 1500 times into one loop
structure graph; then grows the graph to 5213 basic blocks (10 x 10 x 5 nested loops of
two diamonds each), finds its loops once into the same structure graph and 50 more
times into fresh ones, and computes the nesting levels. It answers `[numLoops,
numNodes]`, which AWFY verifies as `[6102, 5213]` for 1500. AWFY runs it with 1500 inner
iterations; here `main(1500, ...)` runs 15 times (`15n * length(IO.args)`).

State: basic blocks are `BB` records in an `Array<BB>` indexed by block name, each with
its in and out edges as lists of block names (the reference's `basicBlockMap` Vector,
grown by doubling when a name does not fit); the graph's edge list is a list of `(from,
to)` pairs. The loop structure graph's `SimpleLoop` records sit in an `Array<SLoop>`
indexed by the loop counter (the reference's `loops` Vector), also doubled when full; a
loop's parent and header are ids, its `basicBlocks` and `children` IdentitySets lists of
ids. The loop finder's UnionFindNodes are three `U32` arrays indexed by DFS number
(`parent`, `bb`, `loop`), beside `last`, `header`, `type`, `nonBackPreds` (sets, each with
its size, as `som.js` keeps it) and `backPreds`; `number` is indexed by block name. All of
it rides in one record `F` with the graph's blocks and the structure graph being filled,
and a field read or write goes through an accessor that opens and rebuilds `F`.
Deviations:
- `number` is an `IdentityDictionary` in the reference (a hash table keyed by block,
  `customHash` = name, made empty for every `findLoops` and resized as it fills); here an
  `Array<U32>` indexed by block name, filled with `UNVISITED` when made. Less work than
  the reference: no hashing, bucket walks or resizes.
- Sets and Vectors of ids are lists in insertion order. `Set.add`, `IdentitySet.add` and
  `nodePool`'s `hasSome` + `append` are one linear walk that rebuilds the list up to where
  it finds the id, or appends it at the end (the reference walks the same distance
  without rebuilding). `Vector.append` on a block's edges and on `backPreds` walks to the
  end; these lists hold at most three ids. The work list is a queue of two lists (front,
  reversed tail) where the reference uses `removeFirst` on a Vector. Contents and
  iteration order are the reference's everywhere.
- Vectors of records grow from 16 slots by doubling (powers of two); the reference's
  from 10. The elements are moved into the new array one by one, as `slice()` copies
  them.
- Block types (`'BB_NONHEADER'`, ...) are `U32` codes.
- The `LoopTesterApp` builders (`buildStraight`, `buildDiamond`, `buildBaseLoop`) return
  only the graph; the caller computes their return value (`start + n`, `start + 3`,
  `from + 10`) itself. Same edges, added in the same order.
- `findSet` keeps the reference's path compression exactly: every node passed is pointed
  at the start node's own parent (`iter.union(this.parent)`), not at the root. The nodes
  to compress are collected in reverse, which does not matter since they all get the
  same parent.
- `findLoops` stops when a node has more than `MAXNONBACKPREDS` non-back predecessors, as
  the reference's `return` does; this never fires here.
- `isAncestor` short-circuits as in the reference: `last[w]` is read only when `w <= v`.
- `findSet` and the work list are `while` loops in the reference, and the depth-first
  search and the nesting-level recursion walk ids the checker cannot see shrink: all
  four are `@unsafe`.

Expected output: AWFY's verification value for 1500 (`[6102, 5213]`), confirmed with the
JavaScript reference (`node check.js havlak 15 1500` verifies). With other dummy-loop
counts the port reproduces every AWFY verification value (1: 1605, 15: 1647, 150: 2052,
15000: 46602; 5213 blocks each time).

## json

The minimal-json parser (Java, by way of AWFY's SOM version) on a 25,820-character JSON
document, a recorded message of the RAP web toolkit (`RAP_BENCHMARK_MINIFIED`).
`verifyResult` checks that its `"head"` is an object and its `"operations"` an array of
156 values; the port prints exactly that. AWFY runs it with 100 inner iterations; here
2,000 (`2000n * length(IO.args)`). The document is a Bend `String` literal at the end of
`main.bend`, split into 200-character pieces joined by `++` (a single 25,820-character
literal overflows the compiler's stack), packed once into an `Array<U32>`, four bytes a
word (byte-words' layout, `tools/lib/byte-words/`), which every iteration reads, as the
JavaScript string constant.

State: the Parser's state (the input, the index of `current`) is the packed input and an
index, a byte read with `byte_at` (`le32_at` for the literals' four bytes), handed from
reader to reader with the heap and the value just read (`P`). The values are a
`JsonValue` datatype with one constructor per class, each a few words: `JsonObject` keeps
the reference's three fields, its `names` and `values` Vectors (each a run of slots in
the heap: start and capacity, and their size) and its `HashIndexTable` (the start of its
32 slots); `JsonArray` its `values` Vector; `JsonNumber` and `JsonString` the start and
length of their text in the input (the reference's `substring`); the three shared
`JsonLiteral` instances are three constructors. The heap is AWFY's object memory: every
`som.Vector`'s storage is a run of slots of one `Array<JsonValue>`, taken at its top on
the first `append` (`INITIAL_SIZE`, 10 slots) and, when full, a run twice as long into
which the old one is copied (`append`'s `storage.slice()`, the old run left behind as
garbage); every `HashIndexTable` is 32 slots, zeroed, of one `Array<U32>`. Both arrays
double when full. Each parse starts them empty again (their tops back at 0), and the
arrays are handed on to the next iteration with the input.
Deviations:
- A `ParseException` is a failure value (`PFail`, `SF`) that every reader passes up
  instead of continuing: the effect of the reference's `throw`. Messages are the
  reference's, except that a truncated literal such as `tru` says `Expected literal
  true` instead of "Unexpected end of input". No error occurs on the document.
- Line and column tracking is left out: `read()` keeps it only for error messages, and
  the document has no newline.
- A string or number points into the input (`substring`). `readEscape` checks an
  escape but leaves it as written (the reference builds the unescaped text in its
  `captureBuffer`); the document has no escape.
- The heap is reused by each parse, where JavaScript's collector reclaims the objects
  of the last one; both a `JsonObject`'s Vectors grow together (their capacities are
  always equal, as in the reference, and both are kept).
- `readValue`, `readArray` and `readObject` recurse on the rest of the input, so they
  are `@unsafe`, as are the scanning loops (strings, numbers, white space).
- `JsonObject.get`'s `indexOf` "not implemented" throw becomes an absent answer, which
  then fails verification. Both lookups succeed on this document.
- An unterminated string fails with "Unexpected end of input"; in the reference,
  `readStringInternal` loops forever at the end of the input.

`list.bend` is the first port, kept as a test of Bend's `String` and `List` handling
(same size and output): the input is the rest of a `String`, handed from reader to
reader; the Vectors are lists built in order with their size, captures cons the
characters read, the `HashIndexTable` a 32-slot `Array<U32>` per object.

Times: a cluster mini (M4), one thread, the median of 5 (wall, then cycles and
instructions); Bend main 7b935ffd and nicolas-abril/bend `opt/integration` 9bce56e6;
`bun check.js json 2000` there (JavaScriptCore); `node check.js json 2000` on the local
M4 (node 26) took 0.53 s. Peak resident: Bend 4.5 MB, bun 128 MB, node 71 MB.

| program | Bend main | Bend opt/integration | bun |
|---|---|---|---|
| `main.bend` (arrays) | 0.21 s, 0.95 G cycles, 6.5 G instructions | 0.10 s, 0.45 G, 3.5 G | 0.43 s, 2.24 G, 13.5 G |
| `list.bend` | 0.84 s, 3.73 G, 16.0 G | 0.00 s, 0.01 G, 0.04 G * | |

\* opt/integration parses the document once: the parse of a shared constant is the
same every iteration, and #2180 (on opt/integration) hoists the harness loop's
`benchmark()` out of the repeat. The array port threads its arrays through the iterations, so every
parse runs.

Expected output: AWFY's `verifyResult`, confirmed with the JavaScript reference (`node
check.js json 2000` verifies).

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

# Not in core: the other micro benchmarks

AWFY's eight other micro benchmarks, ported the same way. They are not in `core.txt`:
each exercises one small thing (a recursion, an array loop, allocation, float arithmetic)
that the core programs already cover.

## list

The Takeuchi-style `tail` recursion on linked lists: `tail(x, y, z)` is `z` unless `y`
is shorter than `x`, when it is `tail` of the three `tail`s of the lists without their
heads in rotation. `benchmark()` runs it on lists of 15, 10 and 6 elements and answers
the length of the result, verified as 10. AWFY runs it with 1500 inner iterations; here
16,000 (`16000n * length(IO.args)`).

State: none mutable. The reference's `Element` lists are built once and never modified,
so a list is a Base `List<&2, U32>` (shared, as the reference's elements are). Deviations:
- `tail`'s recursion is not structural, so it and its helper are `@unsafe`.
- `isShorterThan`'s `while` loop is a structural recursion over both lists; `length` is
  the reference's recursive `1 + next.length()`.
- `tail` never takes `y.next` of an empty `y` (the reference would throw); the port
  answers `z` there, a case that does not occur.

Expected output: AWFY's `verifyResult` (`10`), confirmed with the JavaScript reference
(`node check.js list 16000`).

## mandelbrot

The Computer Language Benchmarks Game's Mandelbrot, as AWFY adapts it: for each point
of a size x size grid over [-1.5, 0.5] x [-1, 1], iterate z = z^2 + c up to 50 times and
record whether |z|^2 passed 4; the escape bits are packed eight to a byte (a row's last
byte padded with zero bits) and the bytes xor-ed into a checksum, which
`mandelbrot(size)` answers. AWFY's inner iterations are the problem size; it verifies 500
as 191, 750 as 50 and 1 as 128, and rebench runs 500. Here `mandelbrot(500)` runs 50
times (`50n * length(IO.args)`) and the last checksum is printed.

State: none beyond loop variables. Rows and columns count down a `Nat`; the escape loop is
a fuel of 50 that carries the last escape test (the reference's `while (notDone && z <
50)`); the accumulator (sum, byteAcc, bitNum) is a triple threaded through the pixels.
Deviations:
- Single precision: all arithmetic is `F32` (the reference: doubles), the reference's
  operations in its order. The escape test is sensitive enough that the checksum
  changes: 18 at size 500, not 191 (12 at 750, not 50; 128 at size 1 either way). A copy of
  `mandelbrot.js` that rounds every operation with `Math.fround` gives the same three
  values, and the port matches it at every size tried (1, 100, 500, 750). AWFY's
  verification can be met at size 1 only. Nothing in the emitted C fuses multiply-adds.
- At a row's end, the shift by `8 - bitNum` takes the count as a `Nat` (`U32.shln`).

Expected output: the `Math.fround` copy of the JavaScript reference at size 500 (`18`),
not AWFY's 191.

## nbody

The Computer Language Benchmarks Game's n-body simulation: the Sun and the four giant
planets, integrated with a fixed step of 0.01; each step updates every pair's
velocities, then every position, and the benchmark answers the system's energy. AWFY's
inner iterations are the number of steps; it verifies 250,000 as -0.1690859889909308 and 1
as -0.16907495402506745, and rebench runs 250,000. Here a new system is advanced 250,000
steps, 30 times (`30n * length(IO.args)`), and the last energy is printed.

State: the bodies are `Body{x, y, z, vx, vy, vz, mass}` records in a `List<&2, Body>`,
rebuilt by each step (the reference updates an `Array` of objects in place). The pair loop
takes body i against the bodies after it and hands both back updated, so every velocity
receives its updates in the reference's order; a second pass moves every body; energy is
a fold over the same pairs. Deviations:
- Single precision: all arithmetic is `F32` (the reference: doubles), each operation the
  reference's, in its order. AWFY checks exact equality with a double that `F32` cannot
  represent, so its verification cannot be met. The port prints -0.16909051, about 2.7e-5
  relative to the double result: exactly what a copy of `nbody.js` that rounds every
  operation with `Math.fround` computes (checked at 0, 1, 10 and 250,000 steps). The same
  copy without the rounding reproduces both of AWFY's values.
- Negative constants are `F32.neg` of the literal, which is exact.
- The energy is printed by `F32.show`: the shortest decimal that reads back as that
  `F32`.
- The reference iterates a fixed-size `Array` with nested index loops; here two
  recursions over a list rebuild the body records (allocation where the reference writes
  fields).

Expected output: the `Math.fround` copy of the JavaScript reference at 250,000 steps
(`-0.16909051`), not AWFY's -0.1690859889909308.

## permute

All permutations of a six-element array by recursive swapping; `benchmark()` answers how
many times `permute` was called, verified as 8660. AWFY runs it with 1000 inner
iterations; here 50,000 (`50000n * length(IO.args)`).

State: the array is an `Array<U32>` threaded with the count in a record `P`; each `swap`
is two reads and two writes, as in the reference. Deviations:
- The array has 8 cells (Bend arrays are powers of two); the reference's 6, of which the
  same 6 are used.
- `permute` and its `for (i = n1; i >= 0; i -= 1)` loop call each other, so both are
  `@unsafe`; the loop counts down a `Nat`.

Expected output: AWFY's `verifyResult` (`8660`), confirmed with the JavaScript reference.

## queens

Eight queens by backtracking, column by column, over arrays of free rows and free
diagonals, stopping at the first solution; `benchmark()` does it ten times (`result =
result && queens()`) and answers whether every search succeeded. AWFY runs it with 1000
inner iterations; here 60,000 (`60000n * length(IO.args)`).

State: the four arrays (`freeRows`, `freeMaxs`, `freeMins`, `queenRows`) are `Array<U32>`
(1 for true, 0 for false; `queenRows`' -1 is 0xFFFFFFFF), allocated afresh by each
`queens()` as in the reference and threaded in a record `Q`. Deviations:
- `placeQueen`'s row loop and its recursion into the next column call each other through
  helpers, so they are `@unsafe`; the row loop counts down a `Nat`.
- `getRowColumn` keeps the reference's short circuit: `freeMaxs` is read only if the row
  is free, `freeMins` only if the diagonal is.
- `benchmark`'s `&&` is kept: a failed search skips the remaining ones. The harness loop's
  conjunction of the benchmark results evaluates every one.

Expected output: AWFY's `verifyResult` (`true`), confirmed with the JavaScript reference.

## sieve

Eratosthenes' sieve over 5000 flags, counting the primes, verified as 669. AWFY runs it
with 3000 inner iterations; here 150,000 (`150000n * length(IO.args)`).

State: the flags are an `Array<U32>` (1 for true), threaded with the prime count.
Deviations:
- The array has 8192 cells (the next power of two), all set to 1 by each `benchmark()`;
  the reference fills 5000. The sieve uses the first 5000.
- The outer `for` loop counts down a `Nat`; the inner `while (k <= size)` loop is an
  `@unsafe` def.

Expected output: AWFY's `verifyResult` (`669`), confirmed with the JavaScript reference.

## storage

An allocation benchmark: a tree of depth 7 whose inner nodes are arrays of four subtrees
and whose leaves are arrays of 1 to 10 cells, the size drawn from AWFY's `Random`;
`benchmark()` answers the number of arrays built, verified as 5461, and drops the tree.
AWFY runs it with 1000 inner iterations; here 15,000 (`15000n * length(IO.args)`).

State: the count and the `Random` seed are a pair threaded through the construction.
Deviations:
- An inner node is a `Node` record of its four subtrees (the reference: an `Array` of 4).
- A leaf is an `Array<U32>` of the smallest power of two of cells that holds the drawn
  size (1, 2, 4, 8 or 16 cells for 1 to 10; the reference: exactly the drawn size, and
  uninitialised), filled with 0.
- `buildTreeDepth`'s four sequential recursive calls hand the count and seed along through
  helper defs, which call back into it, so they are `@unsafe`.
- Nothing reads the tree, as in the reference: a compiler that drops dead values could
  remove the allocation the program is built to measure (as with
  `perceus/rbtree-ck`).

Expected output: AWFY's `verifyResult` (`5461`), confirmed with the JavaScript reference.

## towers

The towers of Hanoi: 14 disks are pushed on pile 0, then the top 13 are moved to pile 1,
every push checking that no disk lands on a smaller one; `benchmark()` answers the number
of moves, verified as 8191. AWFY runs it with 600 inner iterations; here 20,000
(`20000n * length(IO.args)`).

State: a pile is a list of disk sizes (the reference: a linked list of `TowersDisk`
objects, which is the same cons structure); the three piles are an `Array` of lists, from
which a pile is swapped out and back in to pop or push. The move count and an `ok` flag
ride in a record `T`. Deviations:
- The reference's throws (a disk on a smaller one, a pop from an empty pile) clear the
  `ok` flag instead; a cleared flag prints `incorrect result:`. Neither happens.
- The piles array has 4 cells (the reference's 3).
- `moveDisks(disks, ...)` recurses on `disks - 1` as a `Nat`, structurally.

Expected output: AWFY's `verifyResult` (`8191`), confirmed with the JavaScript reference.
