# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, revcomp/revcomp.ocaml-2.ocaml
# (glacialthinker's OCaml program), its input generated in the program by
# clbg/fasta's generator; deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# reverse-complement: for each of the three sequences of fasta's output,
# write its header and then the sequence reversed, each letter replaced by
# its complement (A-T, C-G, and the IUB codes), in lines of 60. Instead of
# writing the output (as large as the input) it prints its byte count and
# FNV-1a hash, as clbg/digest.c computes them from the reference's output.
# The input is fasta's output at n = 5,000,000 times the length of IO.args
# (the Benchmarks Game reads fasta's output at 25,000,000).

import Base

# fasta's output digest, generator and letter selection, as in clbg/fasta

# The output so far, as the digest the program prints: its byte count and
# its FNV-1a hash (32 bits).
type Out is Data:
  Out{bytes: U32, hash: U32}

def put(o: Out, +b: U32) -> Out:
  Out{+n, +h} = o
  Out{U32.inc(n), U32.mul(U32.xor(h, b), 16777619)}

def put.str(s: String, o: Out) -> Out:
  match s:
    case SNil{}:
      o
    case SCon{Chr{+c}, t}:
      put.str(t, put(o, c))

def LINE() -> U32:
  60

def IM() -> U32:
  139968

def IA() -> U32:
  3877

def IC() -> U32:
  29573

def rand(+seed: U32) -> U32:
  U32.mod(U32.add(U32.mul(seed, IA()), IC()), IM())

# An alphabet: its letters and their cumulative probabilities, each the
# count of generator states s for which s / IM, in the reference's double
# arithmetic, is below it (see clbg/README.md)
type Tab is Type:
  Tab{n: U32, p: Array<U32>, c: Array<U32>}

def load(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case Con{x, t}:
      load(t, U32.inc(i), a[i] <- x)

def iub() -> Tab:
  Tab{15,
    load([37792, 54588, 71384, 109176, 111975, 114774, 117574, 120373,
          123172, 125972, 128771, 131570, 134370, 137169, 139968],
         0, [0 : U32*16n]),
    load([97, 99, 103, 116, 66, 68, 72, 75, 77, 78, 82, 83, 86, 87, 89],
         0, [0 : U32*16n])}

def homosapiens() -> Tab:
  Tab{4, load([42404, 70117, 97767, 139968], 0, [0 : U32*4n]),
    load([97, 99, 103, 116], 0, [0 : U32*4n])}

# selectRandom's binary search: Hit when it is over (at index i), Probe
# with p[(lo + hi) / 2] read when hi > lo + 1
type Search is Type:
  Hit{n: U32, p: Array<U32>, c: Array<U32>, i: U32}
  Probe{n: U32, p: Array<U32>, c: Array<U32>, lo: U32, hi: U32, pi: U32}

def probe.read(+n: U32, c: Array<U32>, +lo: U32, +hi: U32,
               r: Array<U32> & U32) -> Search:
  (p, pi) = r
  Probe{n, p, c, lo, hi, pi}

def probe.at(+n: U32, p: Array<U32>, c: Array<U32>, +lo: U32, +hi: U32,
             go: Bool) -> Search:
  match go:
    case False{}:
      Hit{n, p, c, hi}
    case True{}:
      probe.read(n, c, lo, hi, p[U32.shr(U32.add(lo, hi))])

def probe(+n: U32, p: Array<U32>, c: Array<U32>, +lo: U32, +hi: U32) -> Search:
  probe.at(n, p, c, lo, hi, U32.is_gt(hi, U32.inc(lo)))

def halve(+n: U32, p: Array<U32>, c: Array<U32>, +lo: U32, +hi: U32,
          lt: Bool) -> Search:
  match lt:
    case True{}:
      probe(n, p, c, lo, U32.shr(U32.add(lo, hi)))
    case False{}:
      probe(n, p, c, U32.shr(U32.add(lo, hi)), hi)

# the fuel (5) bounds the halvings of 15 entries
def search(fuel: Nat, +x: U32, s: Search) -> Search:
  match fuel s:
    case _ Hit{n, p, c, i}:
      Hit{n, p, c, i}
    case 0n Probe{n, p, c, lo, +hi, pi}:
      Hit{n, p, c, hi}
    case 1n+q Probe{+n, p, c, +lo, +hi, +pi}:
      search(q, x, halve(n, p, c, lo, hi, U32.is_lt(x, pi)))

def pick.fin(+n: U32, p: Array<U32>, r: Array<U32> & U32) -> Tab & U32:
  (c, x) = r
  (Tab{n, p, c}, x)

def pick.hit(s: Search) -> Tab & U32:
  match s:
    case Hit{+n, p, c, +i}:
      pick.fin(n, p, c[i])
    case Probe{+n, p, c, lo, +hi, pi}:
      pick.fin(n, p, c[hi])

def pick.at(+n: U32, +x: U32, p: Array<U32>, c: Array<U32>, first: Bool) ->
  Tab & U32:
  match first:
    case True{}:
      pick.fin(n, p, c[0])
    case False{}:
      pick.hit(search(5n, x, probe(n, p, c, 0, U32.sub(n, 1))))

def pick.first(+n: U32, +x: U32, c: Array<U32>, r: Array<U32> & U32) ->
  Tab & U32:
  (p, +p0) = r
  pick.at(n, x, p, c, U32.is_lt(x, p0))

# selectRandom: the letter for generator state x
def pick(+x: U32, t: Tab) -> Tab & U32:
  Tab{+n, p, c} = t
  pick.first(n, x, c, p[0])

def load.str(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{Chr{c}, t}:
      load.str(t, U32.inc(i), a[i] <- c)

def ALU() -> String:
  "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGG" ++
  "GAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGA" ++
  "CCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAAT" ++
  "ACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCA" ++
  "GCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGG" ++
  "AGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCC" ++
  "AGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"

# The input: fasta's output at n, generated in the program, one section at
# a time, as the reference reads it: a list of the section's lines, the
# last line first. A line is generated letter by letter onto the front of
# a String and reversed once complete.

type Rnd is Type:
  Rnd{t: Tab, seed: U32, line: String}

def rnd.put(+seed: U32, line: String, r: Tab & U32) -> Rnd:
  (t, c) = r
  Rnd{t, seed, SCon{Chr{c}, line}}

def rnd.line(m: Nat, s: Rnd) -> Rnd:
  match m:
    case 0n:
      s
    case 1n+p:
      Rnd{t, +seed, line} = s
      +s1 = rand(seed)
      rnd.line(p, rnd.put(s1, line, pick(s1, t)))

type Rnds is Type:
  Rnds{t: Tab, seed: U32, ls: List<String>}

def rnd.push(ls: List<String>, s: Rnd) -> Rnds:
  Rnd{t, seed, line} = s
  Rnds{t, seed, String.reverse(line) <> ls}

def rnd.lines(k: Nat, +todo: U32, s: Rnds) -> Rnds:
  match k:
    case 0n:
      s
    case 1n+p:
      Rnds{t, seed, ls} = s
      +m = U32.min(todo, LINE())
      rnd.lines(p, U32.sub(todo, m),
        rnd.push(ls, rnd.line(U32.to_nat(m), Rnd{t, seed, ""})))

def nlines(+n: U32) -> Nat:
  U32.to_nat(U32.div(U32.add(n, U32.sub(LINE(), 1)), LINE()))

type Rep is Type:
  Rep{alu: Array<U32>, k: U32, line: String}

def rep.put(+k: U32, line: String, r: Array<U32> & U32) -> Rep:
  (alu, c) = r
  +k1 = U32.inc(k)
  Rep{alu, U32.mul(k1, Bool.to_u32(U32.is_ne(k1, 287))), SCon{Chr{c}, line}}

def rep.line(m: Nat, s: Rep) -> Rep:
  match m:
    case 0n:
      s
    case 1n+p:
      Rep{alu, +k, line} = s
      rep.line(p, rep.put(k, line, alu[k]))

type Reps is Type:
  Reps{alu: Array<U32>, k: U32, ls: List<String>}

def rep.push(ls: List<String>, s: Rep) -> Reps:
  Rep{alu, k, line} = s
  Reps{alu, k, String.reverse(line) <> ls}

def rep.lines(k: Nat, +todo: U32, s: Reps) -> Reps:
  match k:
    case 0n:
      s
    case 1n+p:
      Reps{alu, kk, ls} = s
      +m = U32.min(todo, LINE())
      rep.lines(p, U32.sub(todo, m),
        rep.push(ls, rep.line(U32.to_nat(m), Rep{alu, kk, ""})))

# The reverse-complement: the complement table (the reference's, letters
# to the upper-case complement), the column of the output line (bi), the
# output
type Wr is Type:
  Wr{tab: Array<U32>, bi: U32, o: Out}

def table() -> Array<U32>:
  t = load.str("TVGHEFCDIJMLKNOPQYSAABWXRZ", 65, [32 : U32*256n])
  load.str("TVGHEFCDIJMLKNOPQYSAABWXRZ", 97, t)

# Bytes.set b bi t[c]; a full line of 60 goes out with the newline in front
def wr.put(+bi: U32, o: Out, r: Array<U32> & U32) -> Wr:
  (tab, +c) = r
  +o1 = put(o, c)
  Wr{tab, U32.add(1, U32.mul(bi, Bool.to_u32(U32.is_lt(bi, LINE())))), o1}

def put.nl.at(o: Out, first: Bool) -> Out:
  match first:
    case True{}:
      put(o, 10)
    case False{}:
      o

def put.nl(+bi: U32, o: Out) -> Out:
  put.nl.at(o, U32.is_eq(bi, 1))

def wr.char(+c: U32, w: Wr) -> Wr:
  Wr{tab, +bi, o} = w
  +o1 = put.nl(bi, o)
  wr.put(bi, o1, tab[c])

# one line, from its last letter to its first
def wr.line(s: String, w: Wr) -> Wr:
  match s:
    case SNil{}:
      w
    case SCon{Chr{+c}, t}:
      wr.char(c, wr.line(t, w))

def wr(ls: List<String>, w: Wr) -> Wr:
  match ls:
    case Nil{}:
      w
    case Con{l, t}:
      wr(t, wr.line(l, w))

def wr.text(s: String, w: Wr) -> Wr:
  Wr{tab, bi, o} = w
  Wr{tab, 1, put.str(s, o)}

def wr.reps(r: Reps, w: Wr) -> Wr:
  Reps{alu, k, ls} = r
  wr(ls, w)

def wr.rnds(r: Rnds, w: Wr) -> U32 & Wr:
  Rnds{t, seed, ls} = r
  (seed, wr(ls, w))

def wr.last(r: Rnds, w: Wr) -> Wr:
  Rnds{t, seed, ls} = r
  wr(ls, w)

def three(+n: U32, r: U32 & Wr) -> Wr:
  (+seed, w) = r
  +m = U32.mul(n, 5)
  w = wr.text("\n>THREE Homo sapiens frequency", w)
  wr.text("\n", wr.last(rnd.lines(nlines(m), m, Rnds{homosapiens(), seed, Nil{}}), w))

def two(+n: U32, w: Wr) -> U32 & Wr:
  +m = U32.mul(n, 3)
  w = wr.text("\n>TWO IUB ambiguity codes", w)
  wr.rnds(rnd.lines(nlines(m), m, Rnds{iub(), 42, Nil{}}), w)

def one(+n: U32, w: Wr) -> Wr:
  +m = U32.mul(n, 2)
  alu = load.str(ALU(), 0, [0 : U32*512n])
  w = wr.text(">ONE Homo sapiens alu", w)
  wr.reps(rep.lines(nlines(m), m, Reps{alu, 0, Nil{}}), w)

def show(w: Wr) -> String:
  Wr{tab, bi, o} = w
  Out{+n, +h} = o
  "bytes " ++ U32.show(n) ++ "\nfnv1a " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : U32 = U32.from_nat(Nat.mul(5000000n, List.length(&1, String, args)))
    IO.print(show(three(n, two(n, one(n, Wr{table(), 1, Out{0, 2166136261}})))))
