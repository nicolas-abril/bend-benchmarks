# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/towers.js
# (Are We Fast Yet, Towers); deviations in awfy/README.md.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports).
#
# Towers: the towers of Hanoi with 14 disks on pile 0, moving the top 13 to
# pile 1, with every push checking that no disk lands on a smaller one;
# benchmark() answers the number of moves, which AWFY verifies as 8191. A pile
# is a list of disk sizes (the reference: a linked list of disk objects), the
# three piles an Array of lists, swapped out and back in to pop or push. The
# reference's throws (a big disk on a small one, a pop from an empty pile)
# clear an ok flag instead. The harness loop runs benchmark()
# 20,000 x length(IO.args) times.

import Base

type T is Type:
  T{piles: Array<List<&2, U32>>, moves: U32, ok: Bool}

def push.at(+pile: U32, +d: U32, moves: U32, ok: Bool, r: Array<List<&2, U32>> & List<&2, U32>) -> T:
  match r:
    case (piles, []):
      T{Array.set(List<&2, U32>, piles, pile, [d]), moves, ok}
    case (piles, +top <> rest):
      T{Array.set(List<&2, U32>, piles, pile, d <> top <> rest), moves, ok && U32.is_lt(d, top)}

# pushDisk: a disk of size d onto the pile
def push(+d: U32, +pile: U32, st: T) -> T:
  T{piles, moves, ok} = st
  push.at(pile, d, moves, ok, Array.swap(List<&2, U32>, piles, pile, []))

def pop.at(+pile: U32, moves: U32, ok: Bool, r: Array<List<&2, U32>> & List<&2, U32>) -> T & U32:
  match r:
    case (piles, []):
      (T{piles, moves, False{}}, 0)
    case (piles, top <> rest):
      (T{Array.set(List<&2, U32>, piles, pile, rest), moves, ok}, top)

# popDiskFrom: the top disk's size
def pop(+pile: U32, st: T) -> T & U32:
  T{piles, moves, ok} = st
  pop.at(pile, moves, ok, Array.swap(List<&2, U32>, piles, pile, []))

def moved(st: T) -> T:
  T{piles, moves, ok} = st
  T{piles, U32.inc(moves), ok}

def move_top.at(+to: U32, r: T & U32) -> T:
  (st, +d) = r
  moved(push(d, to, st))

# moveTopDisk
def move_top(+from: U32, +to: U32, st: T) -> T:
  move_top.at(to, pop(from, st))

# moveDisks(n + 1, from, to)
def move_disks(+n: Nat, +from: U32, +to: U32, st: T) -> T:
  match n:
    case 0n:
      move_top(from, to, st)
    case 1n+p:
      +other = U32.sub(U32.sub(3, from), to)
      move_disks(p, other, to, move_top(from, to, move_disks(p, from, other, st)))

# buildTowerAt(pile, disks): disks, disks - 1, ..., 0 (k of them)
def build(+k: Nat, +i: U32, +pile: U32, st: T) -> T:
  match k:
    case 0n:
      st
    case 1n+p:
      build(p, U32.sub(i, 1), pile, push(i, pile, st))

def result(st: T) -> U32 & Bool:
  T{piles, moves, ok} = st
  (moves, ok)

# movesDone = 0; moveDisks(disks, 0, 1)
def benchmark.go(+disks: Nat, st: T) -> U32 & Bool:
  T{piles, m, ok} = st
  result(move_disks(Nat.sub(disks, 1n), 0, 1, T{piles, 0, ok}))

def benchmark(+disks: Nat) -> U32 & Bool:
  benchmark.go(disks, build(1n+disks, U32.from_nat(disks), 0, T{[[] : List<&2, U32>*4n], 0, True{}}))

def check(r: U32 & Bool, x: U32 & Bool) -> U32 & Bool:
  (last, ok) = r
  (+m, good) = x
  (m, ok && good && U32.is_eq(m, 8191))

def run(n: Nat, +disks: Nat, r: U32 & Bool) -> U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      run(p, disks, check(r, benchmark(disks)))

def report(r: U32 & Bool) -> String:
  (+x, ok) = r
  Bool.pick(String, ok, U32.show(x), "incorrect result: " ++ U32.show(x))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(20000n, List.length(&1, String, args))
    IO.print(report(run(n, 13n, (0, True{}))))
