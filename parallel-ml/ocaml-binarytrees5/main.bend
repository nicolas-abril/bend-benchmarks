# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of MPLLang/parallel-ml-bench @ 3831357ad8,
# mpl/bench/ocaml-binarytrees5/main.sml (a MaPLe version of the OCaml
# benchmarks-game binary-trees #5, ocaml-source.ml); deviations in
# parallel-ml/README.md.
# Licence: MIT (LICENSES/parallel-ml-bench-MIT, for the program it ports).
#
# ocaml-binarytrees5: binary trees up to max_depth = 21 (plus the number of
# command-line words, less one); the harness runs -max_depth 19.
# After a stretch tree of depth max_depth + 1 and a long-lived tree of depth
# max_depth, for every depth d = 4, 6, .. up to max_depth, 2^(max_depth - d + 4)
# trees of depth d are built and checked: the iterations are split among
# num_domains = 10 domains that run in parallel (parfor 1), each summing its
# trees' checks sequentially into values[i]. Prints max_depth, the stretch
# tree's check, the long-lived tree's check and the values, as main.sml does.
#
# The values array is shared between the sides of every fork with Base's
# @unsafe Array.fork and Array.join; each domain writes only its own slot.

import Base

type Tree is Data:
  Empty{}
  Node{l: Tree, r: Tree}

def make(+d: Nat) -> Tree:
  match d:
    case 0n:
      Node{Empty{}, Empty{}}
    case 1n+p:
      Node{make(p), make(p)}

def check(t: Tree) -> U32:
  match t:
    case Empty{}:
      0
    case Node{l, r}:
      ((1 + check(l) : U32) + check(r) : U32)

# Util.loop (st, en + 1) 0 (fn (c, _) => c + check (make d))
def calc(+k: Nat, +d: Nat, +c: U32) -> U32:
  match k:
    case 0n:
      c
    case 1n+p:
      calc(p, d, (c + check(make(d)) : U32))

# calculate d st en ind
def calculate(+d: Nat, +st: U32, +en: U32, +ind: U32, v: Array<U32>) -> Array<U32>:
  v[ind] <- calc(U32.to_nat(((en + 1 : U32) - st : U32)), d, 0)

def domain(+d: Nat, +niter: U32, +nd: U32, +i: U32, v: Array<U32>) -> Array<U32>:
  calculate(d, ((i * niter : U32) / nd : U32), (((i + 1) * niter : U32) / nd - 1 : U32), i, v)

# parfor 1 (lo, lo + k) over the domains
@unsafe
def doms(+lo: U32, +k: U32, +d: Nat, +niter: U32, +nd: U32, v: Array<U32>) -> Array<U32>:
  doms.at(U32.is_le(k, 1), lo, k, d, niter, nd, v)

@unsafe
def doms.at(small: Bool, +lo: U32, +k: U32, +d: Nat, +niter: U32, +nd: U32, v: Array<U32>) -> Array<U32>:
  match small:
    case True{}:
      doms.one(U32.is_zero(k), lo, d, niter, nd, v)
    case False{}:
      doms.fork(lo, U32.shr(k), k, d, niter, nd, Array.fork(U32, v))

def doms.one(none: Bool, +lo: U32, +d: Nat, +niter: U32, +nd: U32, v: Array<U32>) -> Array<U32>:
  match none:
    case True{}:
      v
    case False{}:
      domain(d, niter, nd, lo, v)

@unsafe
def doms.fork(+lo: U32, +hf: U32, +k: U32, +d: Nat, +niter: U32, +nd: U32, f: Array<U32> & Array<U32>) -> Array<U32>:
  (v0, v1) = f
  x y = doms(lo, hf, d, niter, nd, v0) doms((lo + hf : U32), (k - hf : U32), d, niter, nd, v1)
  Array.join(U32, x, y)

# loop_depths d: depths d, d + 2, .. (k of them)
@unsafe
def depths(+k: Nat, +d: Nat, +maxd: Nat, +nd: U32, v: Array<U32>) -> Array<U32>:
  match k:
    case 0n:
      v
    case 1n+p:
      depths(p, Nat.add(d, 2n), maxd, nd, doms(0, nd, d, U32.shln(1, Nat.add(Nat.sub(maxd, d), 4n)), nd, v))

@unsafe
def show.go(+k: Nat, +i: U32, a: Array<U32>) -> String:
  match k:
    case 0n:
      ""
    case 1n+p:
      show.put(p, i, a[i])

def show.put(+k: Nat, +i: U32, r: Array<U32> & U32) -> String:
  (a, +x) = r
  ", " ++ U32.show(x) ++ show.go(k, (i + 1 : U32), a)

# Util.summarizeArray 10 Int.toString values (all ten of them)
def summarize(r: Array<U32> & U32) -> String:
  (a, +x) = r
  "[" ++ U32.show(x) ++ show.go(9n, 1, a) ++ "]"

def report(+maxd: Nat, +stretch: U32, long: Tree, v: Array<U32>) -> String:
  "max_depth " ++ Nat.show(maxd) ++ "\nstretch " ++ U32.show(stretch) ++ "\nresult " ++ U32.show(check(long)) ++ "\nvalues " ++ summarize(v[0])

@unsafe
def run(+maxd: Nat) -> String:
  +nd = {10 : U32}
  +stretch = check(make(Nat.add(maxd, 1n)))
  long = make(maxd)
  report(maxd, stretch, long, depths(Nat.add(Nat.div(Nat.sub(maxd, 4n), 2n), 1n), 4n, maxd, nd, Array.new(U32, 4n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.max(6n, Nat.add(20n, List.length(&1, String, args)))))
