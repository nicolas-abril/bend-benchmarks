# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/queens.js
# (Are We Fast Yet, Queens); deviations in awfy/README.md.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports).
#
# Queens: place eight queens by backtracking, column by column, over arrays of
# free rows and free diagonals; stop at the first solution. benchmark() does
# it ten times and answers whether every search succeeded (AWFY verifies
# true). The four arrays are Array<U32> (1 for true, 0 for false; queenRows
# holds -1 as 0xFFFFFFFF) threaded in a record Q. placeQueen's row loop and
# its recursion into the next column call each other, so they are @unsafe.
# The harness loop runs benchmark() 60,000 x length(IO.args) times.

import Base

type Q is Type:
  Q{rows: Array<U32>, maxs: Array<U32>, mins: Array<U32>, qrows: Array<U32>}

# getRowColumn: freeRows[r] && freeMaxs[c + r] && freeMins[c - r + 7], with
# the reference's short circuit
def get.mins(rows: Array<U32>, maxs: Array<U32>, qrows: Array<U32>, r: Array<U32> & U32) -> Q & Bool:
  (mins, x) = r
  (Q{rows, maxs, mins, qrows}, U32.is_ne(x, 0))

def get.maxs.at(+r: U32, +c: U32, rows: Array<U32>, maxs: Array<U32>, mins: Array<U32>, qrows: Array<U32>,
                free: Bool) -> Q & Bool:
  match free:
    case True{}:
      get.mins(rows, maxs, qrows, Array.get(U32, mins, U32.sub(U32.add(c, 7), r)))
    case False{}:
      (Q{rows, maxs, mins, qrows}, False{})

def get.maxs(+r: U32, +c: U32, rows: Array<U32>, mins: Array<U32>, qrows: Array<U32>, m: Array<U32> & U32) -> Q & Bool:
  match m:
    case (maxs, +x):
      get.maxs.at(r, c, rows, maxs, mins, qrows, U32.is_ne(x, 0))

def get.rows.at(+r: U32, +c: U32, rows: Array<U32>, maxs: Array<U32>, mins: Array<U32>, qrows: Array<U32>,
                free: Bool) -> Q & Bool:
  match free:
    case True{}:
      get.maxs(r, c, rows, mins, qrows, Array.get(U32, maxs, U32.add(c, r)))
    case False{}:
      (Q{rows, maxs, mins, qrows}, False{})

def get.rows(+r: U32, +c: U32, maxs: Array<U32>, mins: Array<U32>, qrows: Array<U32>, m: Array<U32> & U32) -> Q & Bool:
  match m:
    case (rows, +x):
      get.rows.at(r, c, rows, maxs, mins, qrows, U32.is_ne(x, 0))

def get_row_column(+r: U32, +c: U32, st: Q) -> Q & Bool:
  Q{rows, maxs, mins, qrows} = st
  get.rows(r, c, maxs, mins, qrows, Array.get(U32, rows, r))

# setRowColumn
def set_row_column(+r: U32, +c: U32, +v: U32, st: Q) -> Q:
  Q{rows, maxs, mins, qrows} = st
  Q{rows[r] <- v, maxs[U32.add(c, r)] <- v, mins[U32.sub(U32.add(c, 7), r)] <- v, qrows}

def set_queen(+r: U32, +c: U32, st: Q) -> Q:
  Q{rows, maxs, mins, qrows} = st
  Q{rows, maxs, mins, qrows[r] <- c}

# placeQueen(c): try rows r, r + 1, ..., 7 (k of them)
@unsafe def place(+c: U32, +r: U32, k: Nat, st: Q) -> Q & Bool:
  match k:
    case 0n:
      (st, False{})
    case 1n+q:
      place.test(c, r, q, get_row_column(r, c, st))

@unsafe def place.test(+c: U32, +r: U32, q: Nat, x: Q & Bool) -> Q & Bool:
  match x:
    case (st, False{}):
      place(c, U32.inc(r), q, st)
    case (st, True{}):
      place.hit(c, r, q, set_row_column(r, c, 0, set_queen(r, c, st)), U32.is_eq(c, 7))

@unsafe def place.hit(+c: U32, +r: U32, q: Nat, st: Q, last: Bool) -> Q & Bool:
  match last:
    case True{}:
      (st, True{})
    case False{}:
      place.next(c, r, q, place(U32.inc(c), 0, 8n, st))

@unsafe def place.next(+c: U32, +r: U32, q: Nat, x: Q & Bool) -> Q & Bool:
  match x:
    case (st, True{}):
      (st, True{})
    case (st, False{}):
      place(c, U32.inc(r), q, set_row_column(r, c, 1, st))

def result(x: Q & Bool) -> Bool:
  (st, b) = x
  b

def queens(+one: U32) -> Bool:
  result(place(0, 0, 8n, Q{[one : U32*8n], [one : U32*16n], [one : U32*16n], [4294967295 : U32*8n]}))

# result = result && queens(), ten times
def benchmark.go(n: Nat, +one: U32, ok: Bool) -> Bool:
  match n ok:
    case 0n _:
      ok
    case 1n+p True{}:
      benchmark.go(p, one, queens(one))
    case 1n+p False{}:
      False{}

def benchmark(+one: U32) -> Bool:
  benchmark.go(10n, one, True{})

def run(n: Nat, +one: U32, ok: Bool) -> Bool:
  match n:
    case 0n:
      ok
    case 1n+p:
      run(p, one, benchmark(one) && ok)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(60000n, List.length(&1, String, args))
    IO.print(Bool.pick(String, run(n, 1, True{}), "true", "incorrect result: false"))
