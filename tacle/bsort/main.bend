# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's bsort (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/bsort/bsort.c, MRTC's bsort100); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports "may be used, modified, and
# re-distributed freely" (its header, kept in tacle/reference/bsort/bsort.c).
#
# bsort: bubble-sort 100 C ints, RUNS times; run k sorts -1 - k, -2 - k, ..,
# -100 - k (TACLeBench's input, -1 .. -100, shifted by k), which is in reverse
# order, so every run does the same 99 passes, each breaking once Index passes
# SIZE - i, as bsort.c's. The array is an Array<U32> holding the C ints in two's
# complement, compared as signed. Prints the run count and a hash of every
# sorted array, h = h * 31 + value. RUNS is 180,000 times the number of
# command-line words (1 with no arguments).

import Base

# a > b as C ints (two's complement in a U32)
def gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def step.swap(swap: Bool, +i: U32, +x: U32, +y: U32, sorted: Bool, a: Array<U32>) -> Array<U32> & Bool:
  match swap:
    case True{}:
      a[i] <- y
      a[(i + 1 : U32)] <- x
      (a, False{})
    case False{}:
      (a, sorted)

def step.y(+i: U32, +x: U32, sorted: Bool, r: Array<U32> & U32) -> Array<U32> & Bool:
  (a, +y) = r
  step.swap(gt(x, y), i, x, y, sorted, a)

def step(+i: U32, sorted: Bool, r: Array<U32> & U32) -> Array<U32> & Bool:
  (a, +x) = r
  step.y(i, x, sorted, a[(i + 1 : U32)])

# the inner loop: Index from idx while c > 0, breaking when Index > SIZE - i
@unsafe def pass(c: Nat, +idx: U32, +lim: U32, sorted: Bool, a: Array<U32>) -> Array<U32> & Bool:
  match c:
    case 0n:
      (a, sorted)
    case 1n+p:
      pass.at(p, idx, lim, sorted, gt(idx, lim), a)

@unsafe def pass.at(p: Nat, +idx: U32, +lim: U32, sorted: Bool, stop: Bool, a: Array<U32>) -> Array<U32> & Bool:
  match stop:
    case True{}:
      (a, sorted)
    case False{}:
      pass.next(p, idx, lim, step(idx, sorted, a[idx]))

@unsafe def pass.next(p: Nat, +idx: U32, +lim: U32, r: Array<U32> & Bool) -> Array<U32> & Bool:
  (a, sorted) = r
  pass(p, (idx + 1 : U32), lim, sorted, a)

# the outer loop: i from 0 while c > 0, ending after a pass that swapped nothing
@unsafe def sort(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      sort.at(p, i, pass(99n, 0, (100 - i : U32), True{}, a))

@unsafe def sort.at(p: Nat, +i: U32, r: Array<U32> & Bool) -> Array<U32>:
  (a, sorted) = r
  match sorted:
    case True{}:
      a
    case False{}:
      sort(p, (i + 1 : U32), a)

# bsort_Initialize, shifted by run k: Array[Index] = -(Index + 1) - k
def init(c: Nat, +i: U32, +k: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      init(p, (i + 1 : U32), k, a[i] <- (0 - (i + 1) - k : U32))

# h = h * 31 + value over the 100 values, in order
@unsafe def hash(c: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hash.at(p, i, h, a[i])

@unsafe def hash.at(p: Nat, +i: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hash(p, (i + 1 : U32), (h * 31 + x : U32), a)

@unsafe def runs(n: Nat, +k: U32, +h: U32, a: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, hash(100n, 0, h, sort(99n, 0, init(100n, 0, k, a))))

@unsafe def runs.at(n: Nat, +k: U32, r: Array<U32> & U32) -> U32:
  (a, +h) = r
  runs(n, (k + 1 : U32), h, a)

def run(+n: Nat) -> String:
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, Array.new(U32, 7n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(180000n, List.length(&1, String, args))))
