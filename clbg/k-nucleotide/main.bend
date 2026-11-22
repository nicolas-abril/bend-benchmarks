# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, knucleotide/knucleotide.ocaml
# (Troestler Christophe's OCaml program, modified by Mauricio Fernandez and
# glacialthinker), its input generated in the program by clbg/fasta's
# generator; deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# k-nucleotide: take fasta's sequence THREE (5n letters), upper-cased; count
# its 1-mers and 2-mers in a hash table keyed by strings and print their
# frequencies, sorted; then count the 3-, 4-, 6-, 12- and 18-mers and print
# the counts of GGT, GGTA, GGTATT, GGTATTTTAATT and GGTATTTTAATTTATAGT.
# n = 250,000 times the length of IO.args (the Benchmarks Game reads fasta's
# output at 25,000,000).

import Base

# fasta's generator and its letter selection, as in clbg/fasta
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

# fasta's sequence THREE, upper-cased: 5n letters, after the 3n draws of TWO
def skip(k: Nat, +seed: U32) -> U32:
  match k:
    case 0n:
      seed
    case 1n+p:
      skip(p, rand(seed))

type Gen is Type:
  Gen{t: Tab, seed: U32, dna: Array<U32>}

def gen.put(+i: U32, +seed: U32, dna: Array<U32>, r: Tab & U32) -> Gen:
  (t, c) = r
  Gen{t, seed, dna[i] <- U32.sub(c, 32)}

def gen(n: Nat, +i: U32, g: Gen) -> Gen:
  match n:
    case 0n:
      g
    case 1n+p:
      Gen{t, +seed, dna} = g
      +s1 = rand(seed)
      gen(p, U32.inc(i), gen.put(i, s1, dna, pick(s1, t)))

def gen.dna(g: Gen) -> Array<U32>:
  Gen{t, seed, dna} = g
  dna

# The hash table: buckets of (key, count) chains, the key a String, the
# hash OCaml's h * 5 + code, the bucket its low B bits
type Chain is Data:
  CNil{}
  CCons{key: String, n: U32, t: Chain}

def B() -> Nat:
  18n

def hash(s: String, +h: U32) -> U32:
  match s:
    case SNil{}:
      h
    case SCon{Chr{c}, t}:
      hash(t, U32.add(U32.mul(h, 5), c))

def bucket(+h: U32) -> U32:
  U32.and(h, U32.sub(U32.shln(1, B()), 1))

# add one to key's count; eq: the chain's first key equals key
def bump(c: Chain, eq: Bool, +key: String) -> Chain:
  match c eq:
    case CNil{} _:
      CCons{key, 1, CNil{}}
    case CCons{k, n, t} True{}:
      CCons{k, U32.inc(n), t}
    case CCons{k, n, CNil{}} False{}:
      CCons{k, n, CCons{key, 1, CNil{}}}
    case CCons{k, n, CCons{+k2, n2, t2}} False{}:
      CCons{k, n, bump(CCons{k2, n2, t2}, String.eq(k2, key), key)}

def bump.start(c: Chain, +key: String) -> Chain:
  match c:
    case CNil{}:
      CCons{key, 1, CNil{}}
    case CCons{+k, n, t}:
      bump(CCons{k, n, t}, String.eq(k, key), key)

# key's count, 0 when absent; eq as in bump
def find(c: Chain, eq: Bool, +key: String) -> U32:
  match c eq:
    case CNil{} _:
      0
    case CCons{k, n, t} True{}:
      n
    case CCons{k, n, CNil{}} False{}:
      0
    case CCons{k, n, CCons{+k2, n2, t2}} False{}:
      find(CCons{k2, n2, t2}, String.eq(k2, key), key)

def find.start(+key: String, c: Chain) -> U32:
  match c:
    case CNil{}:
      0
    case CCons{+k, n, t}:
      find(CCons{k, n, t}, String.eq(k, key), key)

# the key at i: k letters of dna, read back to front
type KeyAt is Type:
  KeyAt{dna: Array<U32>, key: String}

def key.put(acc: String, r: Array<U32> & U32) -> KeyAt:
  (dna, c) = r
  KeyAt{dna, SCon{Chr{c}, acc}}

def key(k: Nat, +j: U32, kd: KeyAt) -> KeyAt:
  match k:
    case 0n:
      kd
    case 1n+p:
      KeyAt{dna, acc} = kd
      key(p, U32.sub(j, 1), key.put(acc, dna[j]))

def add.put(+b: U32, +key: String, r: Array<Chain> & Chain) -> Array<Chain>:
  (tab, c) = r
  Array.set(Chain, tab, b, bump.start(c, key))

def add(tab: Array<Chain>, +key: String) -> Array<Chain>:
  +b = bucket(hash(key, 0))
  add.put(b, key, Array.swap(Chain, tab, b, CNil{}))

type Count is Type:
  Count{dna: Array<U32>, tab: Array<Chain>}

def count.add(tab: Array<Chain>, kd: KeyAt) -> Count:
  KeyAt{dna, key} = kd
  Count{dna, add(tab, key)}

# counts: the k-letter keys at 0 .. len - k into the table
def count(n: Nat, +k: Nat, +i: U32, c: Count) -> Count:
  match n:
    case 0n:
      c
    case 1n+p:
      Count{dna, tab} = c
      +j = U32.add(i, U32.from_nat(k))
      count(p, k, U32.inc(i),
        count.add(tab, key(k, U32.sub(j, 1), KeyAt{dna, SNil{}})))

def counts(+len: U32, +k: Nat, dna: Array<U32>) -> Count:
  +n = U32.to_nat(U32.sub(U32.inc(len), U32.from_nat(k)))
  count(n, k, 0, Count{dna, Array.new(Chain, B(), CNil{})})

# write_frequencies: every (key, count) in the table, sorted by count
# descending, then key ascending, with its percentage of the total
type Freq is Data:
  Freq{key: String, n: U32}

def chain.list(c: Chain, acc: List<&2, Freq>) -> List<&2, Freq>:
  match c:
    case CNil{}:
      acc
    case CCons{k, n, t}:
      chain.list(t, Freq{k, n} <> acc)

def table.list.at(acc: List<&2, Freq>, r: Array<Chain> & Chain) ->
  Array<Chain> & List<&2, Freq>:
  (tab, c) = r
  (tab, chain.list(c, acc))

def table.list(n: Nat, +i: U32, r: Array<Chain> & List<&2, Freq>) ->
  Array<Chain> & List<&2, Freq>:
  match n:
    case 0n:
      r
    case 1n+p:
      (tab, acc) = r
      table.list(p, U32.inc(i),
        table.list.at(acc, Array.swap(Chain, tab, i, CNil{})))

def str.le(a: String, b: String) -> Bool:
  match a b:
    case SNil{} _:
      True{}
    case SCon{h, t} SNil{}:
      False{}
    case SCon{Chr{+x}, t} SCon{Chr{+y}, u}:
      Bool.or(U32.is_lt(x, y), Bool.and(U32.is_eq(x, y), str.le(t, u)))

def freq.le(a: Freq, b: Freq) -> Bool:
  match a b:
    case Freq{k1, +n1} Freq{k2, +n2}:
      Bool.or(U32.is_gt(n1, n2), Bool.and(U32.is_eq(n1, n2), str.le(k1, k2)))

def total(xs: List<&2, Freq>, +t: Nat) -> Nat:
  match xs:
    case Nil{}:
      t
    case Con{Freq{k, n}, r}:
      total(r, Nat.add(t, U32.to_nat(n)))

def pad3(+x: Nat) -> String:
  Nat.show(Nat.div(x, 100n)) ++ Nat.show(Nat.mod(Nat.div(x, 10n), 10n))
    ++ Nat.show(Nat.mod(x, 10n))

# 100 * n / t with three decimals, rounded to nearest
def percent(+n: Nat, +t: Nat) -> String:
  +q = Nat.div(Nat.add(Nat.mul(n, 200000n), t), Nat.mul(t, 2n))
  Nat.show(Nat.div(q, 1000n)) ++ "." ++ pad3(Nat.mod(q, 1000n))

def lines(xs: List<&2, Freq>, +t: Nat) -> String:
  match xs:
    case Nil{}:
      "\n"
    case Con{Freq{k, n}, r}:
      k ++ " " ++ percent(U32.to_nat(n), t) ++ "\n" ++ lines(r, t)

def freqs.show(xs: List<&2, Freq>) -> String:
  +ys = xs
  lines(List.sort(~Freq, ~freq.le, ys), total(ys, 0n))

type Out is Type:
  Out{dna: Array<U32>, text: String}

def freqs.fin(dna: Array<U32>, r: Array<Chain> & List<&2, Freq>) -> Out:
  (tab, xs) = r
  Out{dna, freqs.show(xs)}

def freqs.table(c: Count) -> Out:
  Count{dna, tab} = c
  freqs.fin(dna, table.list(U32.to_nat(U32.shln(1, B())), 0,
    (tab, Nil{})))

def freqs(+len: U32, +k: Nat, dna: Array<U32>) -> Out:
  freqs.table(counts(len, k, dna))

# write_count: the count of one key, a tab, the key
def look.fin(+key: String, dna: Array<U32>, r: Array<Chain> & Chain) -> Out:
  (tab, c) = r
  Out{dna, U32.show(find.start(key, c)) ++ "\t" ++ key ++ "\n"}

def look(+key: String, c: Count) -> Out:
  Count{dna, tab} = c
  look.fin(key, dna, Array.swap(Chain, tab, bucket(hash(key, 0)), CNil{}))

def write_count(+len: U32, +key: String, dna: Array<U32>) -> Out:
  look(key, counts(len, String.length(key), dna))

def app(a: String, o: Out) -> Out:
  Out{dna, b} = o
  Out{dna, a ++ b}

def step.freqs(+len: U32, +k: Nat, o: Out) -> Out:
  Out{dna, a} = o
  app(a, freqs(len, k, dna))

def step.count(+len: U32, +key: String, o: Out) -> Out:
  Out{dna, a} = o
  app(a, write_count(len, key, dna))

def text(o: Out) -> String:
  Out{dna, t} = o
  t

def run(+len: U32, dna: Array<U32>) -> String:
  o = step.freqs(len, 2n, step.freqs(len, 1n, Out{dna, ""}))
  o = step.count(len, "GGT", o)
  o = step.count(len, "GGTA", o)
  o = step.count(len, "GGTATT", o)
  o = step.count(len, "GGTATTTTAATT", o)
  text(step.count(len, "GGTATTTTAATTTATAGT", o))

def depth(+n: U32) -> Nat:
  Nat.add(U32.log2(U32.sub(n, 1)), 1n)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : U32 = U32.from_nat(Nat.mul(250000n, List.length(&1, String, args)))
    +len : U32 = U32.mul(n, 5)
    +seed : U32 = skip(U32.to_nat(U32.mul(n, 3)), 42)
    dna : Array<U32> = gen.dna(gen(U32.to_nat(len), 0,
      Gen{homosapiens(), seed, Array.new(U32, depth(len), 0)}))
    IO.write(run(len, dna))
