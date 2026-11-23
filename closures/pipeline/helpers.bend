# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
#
# pipeline: n = 20,000,000 readings (times the number of command-line words),
# each parsed, checked against a window and scaled through three nested
# Base Result.bind calls; each bind's lambda captures the window, the scale
# and the reading's index. Prints the folded sum and the total refusal code.
# helpers.bend: the same with each bind a helper def matching the step before.

import Base

# mpllib's Util.hash32
def hash(+a0: U32) -> U32:
  +a1 = (a0 + 2127912214 + U32.shln(a0, 12n) : U32)
  +a2 = ((a1 .^. 3345072700) .^. U32.shrn(a1, 19n) : U32)
  +a3 = (a2 + 374761393 + U32.shln(a2, 5n) : U32)
  +a4 = ((a3 + 3550635116) .^. U32.shln(a3, 9n) : U32)
  +a5 = (a4 + 4251993797 + U32.shln(a4, 3n) : U32)
  ((a5 .^. 3042594569) .^. U32.shrn(a5, 16n) : U32)

def pick(ok: Bool, +code: U32, +x: U32) -> Result<&2, &2, U32, U32>:
  match ok:
    case True{}:
      Done{x}
    case False{}:
      Fail{code}

# reading i: its hash, refused (code 1) when it is a multiple of 17
def parse(+i: U32) -> Result<&2, &2, U32, U32>:
  +h = hash(i)
  pick(Bool.not(U32.is_zero((h % 17 : U32))), 1, U32.shrn(h, 8n))

# within [lo, hi), else code 2
def check(+x: U32, +lo: U32, +hi: U32) -> Result<&2, &2, U32, U32>:
  pick(U32.is_le(lo, x) && U32.is_lt(x, hi), 2, (x - lo : U32))

# a * y + b, refused (code 3) past a cap
def scale(+y: U32, +a: U32, +b: U32, +cap: U32) -> Result<&2, &2, U32, U32>:
  +z = (a * y + b : U32)
  pick(U32.is_lt(z, cap), 3, z)

type Tally is Data:
  Tally{sum: U32, bad: U32}

def tally(t: Tally, r: Result<&2, &2, U32, U32>) -> Tally:
  match t r:
    case Tally{+s, +b} Fail{+c}:
      Tally{s, (b + c : U32)}
    case Tally{+s, +b} Done{+v}:
      Tally{(s .^. (v + s * 31 : U32) : U32), b}

# the binds as helper defs: each matches the step before and goes on
def step.z(+i: U32, r: Result<&2, &2, U32, U32>) -> Result<&2, &2, U32, U32>:
  match r:
    case Fail{+c}:
      Fail{c}
    case Done{+z}:
      Done{(z .^. i : U32)}

def step.y(+i: U32, +a: U32, +b: U32, r: Result<&2, &2, U32, U32>) -> Result<&2, &2, U32, U32>:
  match r:
    case Fail{+c}:
      Fail{c}
    case Done{+y}:
      step.z(i, scale(y, a, (b + i : U32), 4000000000))

def step.x(+i: U32, +lo: U32, +hi: U32, +a: U32, +b: U32, r: Result<&2, &2, U32, U32>) -> Result<&2, &2, U32, U32>:
  match r:
    case Fail{+c}:
      Fail{c}
    case Done{+x}:
      step.y(i, a, b, check(x, lo, hi))

def run(n: Nat, +i: U32, +lo: U32, +hi: U32, +a: U32, +b: U32, t: Tally) -> Tally:
  match n:
    case 0n:
      t
    case 1n+p:
      run(p, (i + 1 : U32), lo, hi, a, b, tally(t, step.x(i, lo, hi, a, b, parse(i))))

def show(t: Tally) -> String:
  match t:
    case Tally{+s, +b}:
      "sum " ++ U32.show(s) ++ "\nrefusals " ++ U32.show(b)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(show(run(Nat.mul(20000000n, List.length(&1, String, args)), 0, 1000, 15000000, 7, 3, Tally{0, 0})))
