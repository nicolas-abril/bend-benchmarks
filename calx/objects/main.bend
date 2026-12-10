# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/objects/objects.c (the
# workload of objects.calx and objects.py); deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# objects: many small objects. 20 rounds of `per` records, each an id, a name
# "item-<id>" made with formatting and a list of 1 + id % 8 numbers id * k
# (k = 1, 2, ...). Each round's records are built into a list, then summed
# (their values and the lengths of their names, into one total), then the one
# in 16 whose id is a multiple of 16 kept for the rest of the run and the
# others dropped. Prints the total, and the count of the kept records, the
# lengths of their names and the sum of their values. per = 200,000 times the
# number of command-line words (calx runs 20 rounds of 200,000, this size).

import Base

type Record is Data:
  Record{id: Nat, name: String, values: List<&2, Nat>}

# id * j, id * (j + 1), ...: k of them
def values(k: Nat, +id: Nat, +j: Nat) -> List<&2, Nat>:
  match k:
    case 0n:
      []
    case 1n+p:
      (id * j : Nat) <> values(p, id, 1n+j)

def record(+id: Nat) -> Record:
  Record{id, "item-" ++ Nat.show(id), values(1n+(id % 8n : Nat), id, 1n)}

# the records id .. id + k - 1, in order
def batch(k: Nat, +id: Nat) -> List<&2, Record>:
  match k:
    case 0n:
      []
    case 1n+p:
      record(id) <> batch(p, 1n+id)

def vsum(xs: List<&2, Nat>, +acc: Nat) -> Nat:
  match xs:
    case Nil{}:
      acc
    case Con{x, t}:
      vsum(t, (acc + x : Nat))

def tally.put(r: Record, rest: List<&2, Record> & Nat) -> List<&2, Record> & Nat:
  (rs, +s) = rest
  (r <> rs, s)

# the records, handed back, and acc plus their values and name lengths
def tally(rs: List<&2, Record>, +acc: Nat) -> List<&2, Record> & Nat:
  match rs:
    case Nil{}:
      ([], acc)
    case Con{Record{+id, +name, +vs}, t}:
      tally.put(Record{id, name, vs},
        tally(t, (acc + vsum(vs, 0n) + String.length(name) : Nat)))

def keep.if(hit: Bool, r: Record, kept: List<&2, Record>) -> List<&2, Record>:
  match hit:
    case True{}:
      r <> kept
    case False{}:
      kept

def keep.one(r: Record, kept: List<&2, Record>) -> List<&2, Record>:
  Record{+id, name, vs} = r
  keep.if(Nat.is_eq((id % 16n : Nat), 0n), Record{id, name, vs}, kept)

# the records whose id is a multiple of 16 onto kept; the others dropped
def keep(rs: List<&2, Record>, kept: List<&2, Record>) -> List<&2, Record>:
  match rs:
    case Nil{}:
      kept
    case Con{r, t}:
      keep(t, keep.one(r, kept))

type Run is Type:
  Run{total: Nat, kept: List<&2, Record>}

def round.end(kept: List<&2, Record>, r: List<&2, Record> & Nat) -> Run:
  (rs, +total) = r
  Run{total, keep(rs, kept)}

def rounds(k: Nat, +round: Nat, +per: Nat, s: Run) -> Run:
  match k:
    case 0n:
      s
    case 1n+p:
      Run{+total, kept} = s
      rounds(p, 1n+round, per,
        round.end(kept, tally(batch(per, (round * per : Nat)), total)))

# the kept records' count, name lengths and values
def sums(rs: List<&2, Record>, +n: Nat, +names: Nat, +vals: Nat) -> String:
  match rs:
    case Nil{}:
      Nat.show(n) ++ " " ++ Nat.show(names) ++ " " ++ Nat.show(vals)
    case Con{Record{id, name, vs}, t}:
      sums(t, 1n+n, (names + String.length(name) : Nat), vsum(vs, vals))

def report(r: Run) -> String:
  Run{+total, kept} = r
  "total " ++ Nat.show(total) ++ "\nkept " ++ sums(kept, 0n, 0n, 0n) ++ "\n"

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +per : Nat = (200000n * List.length(&1, String, args) : Nat)
    IO.write(report(rounds(20n, 0n, per, Run{0n, []})))
