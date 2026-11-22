# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, fasta/fasta.gcc (Paul
# Hsieh's C program); deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# fasta: write three DNA sequences in FASTA format, lines of 60: 2n letters
# repeating the ALU sequence, then 3n and 5n letters drawn from two weighted
# alphabets with the linear congruential generator s = (s * 3877 + 29573)
# mod 139968 and a binary search over the cumulative probabilities. Instead
# of writing the output (254 MB at n = 25,000,000) it prints the output's
# byte count and FNV-1a hash, which clbg/digest.c computes from the
# reference's output. n = 25,000,000 (the Benchmarks Game's size) times
# the length of IO.args.

import Base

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

# makeRandomFasta's state: the alphabet, the generator, the output
type Rnd is Type:
  Rnd{t: Tab, seed: U32, o: Out}

def rnd.put(+seed: U32, o: Out, r: Tab & U32) -> Rnd:
  (t, +c) = r
  Rnd{t, seed, put(o, c)}

def rnd.line(m: Nat, s: Rnd) -> Rnd:
  match m:
    case 0n:
      Rnd{t, seed, o} = s
      Rnd{t, seed, put(o, 10)}
    case 1n+p:
      Rnd{t, +seed, o} = s
      +s1 = rand(seed)
      rnd.line(p, rnd.put(s1, o, pick(s1, t)))

def rnd.lines(k: Nat, +todo: U32, s: Rnd) -> Rnd:
  match k:
    case 0n:
      s
    case 1n+p:
      +m = U32.min(todo, LINE())
      rnd.lines(p, U32.sub(todo, m), rnd.line(U32.to_nat(m), s))

def nlines(+n: U32) -> Nat:
  U32.to_nat(U32.div(U32.add(n, U32.sub(LINE(), 1)), LINE()))

def rnd.fasta(head: String, t: Tab, +n: U32, +seed: U32, o: Out) -> Rnd:
  rnd.lines(nlines(n), n, Rnd{t, seed, put.str(head, o)})

def rnd.out(s: Rnd) -> U32 & Out:
  Rnd{t, seed, o} = s
  (seed, o)

# makeRepeatFasta's state: alu, the position in it, the output
type Rep is Type:
  Rep{alu: Array<U32>, k: U32, o: Out}

def rep.put(+k: U32, o: Out, r: Array<U32> & U32) -> Rep:
  (alu, +c) = r
  +k1 = U32.inc(k)
  Rep{alu, U32.mul(k1, Bool.to_u32(U32.is_ne(k1, 287))), put(o, c)}

def rep.line(m: Nat, s: Rep) -> Rep:
  match m:
    case 0n:
      Rep{alu, k, o} = s
      Rep{alu, k, put(o, 10)}
    case 1n+p:
      Rep{alu, +k, o} = s
      rep.line(p, rep.put(k, o, alu[k]))

def rep.lines(k: Nat, +todo: U32, s: Rep) -> Rep:
  match k:
    case 0n:
      s
    case 1n+p:
      +m = U32.min(todo, LINE())
      rep.lines(p, U32.sub(todo, m), rep.line(U32.to_nat(m), s))

def rep.out(s: Rep) -> Out:
  Rep{alu, k, o} = s
  o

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

def rep.fasta(head: String, +n: U32, o: Out) -> Out:
  alu = load.str(ALU(), 0, [0 : U32*512n])
  rep.out(rep.lines(nlines(n), n, Rep{alu, 0, put.str(head, o)}))

def rnd.done(s: Rnd) -> Out:
  Rnd{t, seed, o} = s
  o

def three(+n: U32, r: U32 & Out) -> Out:
  (+seed, o) = r
  rnd.done(rnd.fasta(">THREE Homo sapiens frequency\n", homosapiens(),
    U32.mul(n, 5), seed, o))

def two(+n: U32, o: Out) -> Out:
  three(n, rnd.out(rnd.fasta(">TWO IUB ambiguity codes\n", iub(),
    U32.mul(n, 3), 42, o)))

def show(o: Out) -> String:
  Out{+n, +h} = o
  "bytes " ++ U32.show(n) ++ "\nfnv1a " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : U32 = U32.from_nat(Nat.mul(25000000n, List.length(&1, String, args)))
    o : Out = rep.fasta(">ONE Homo sapiens alu\n", U32.mul(n, 2),
      Out{0, 2166136261})
    IO.print(show(two(n, o)))
