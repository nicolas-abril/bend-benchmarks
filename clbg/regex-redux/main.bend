# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, regexredux/regexredux.python3
# (Dominique Wahli's, Ahmad Syukri's and Justin Peel's Python program), with
# a small regex engine written here in Bend and its input generated in the
# program by clbg/fasta's generator; deviations in clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# regex-redux: take fasta's output, delete its header lines and newlines
# with the regex >.*\n|\n, count the matches of nine patterns of DNA
# variants, apply five substitutions of IUB codes in turn, and print the
# counts and the three lengths. n = 250,000 times the length of IO.args
# (the Benchmarks Game reads fasta's output at 5,000,000).

import Base

# The input: fasta's output at n, generated in the program with clbg/fasta's
# generator, selection and ALU repeat, as text (headers, lines of 60,
# newlines), built last character first and reversed once.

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

def push.str(s: String, acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{c, t}:
      push.str(t, SCon{c, acc})

type Rnd is Type:
  Rnd{t: Tab, seed: U32, acc: String}

def rnd.put(+seed: U32, acc: String, r: Tab & U32) -> Rnd:
  (t, c) = r
  Rnd{t, seed, SCon{Chr{c}, acc}}

def rnd.line(m: Nat, s: Rnd) -> Rnd:
  match m:
    case 0n:
      Rnd{t, seed, acc} = s
      Rnd{t, seed, SCon{Chr{10}, acc}}
    case 1n+p:
      Rnd{t, +seed, acc} = s
      +s1 = rand(seed)
      rnd.line(p, rnd.put(s1, acc, pick(s1, t)))

def rnd.lines(k: Nat, +todo: U32, s: Rnd) -> Rnd:
  match k:
    case 0n:
      s
    case 1n+p:
      +m = U32.min(todo, LINE())
      rnd.lines(p, U32.sub(todo, m), rnd.line(U32.to_nat(m), s))

def nlines(+n: U32) -> Nat:
  U32.to_nat(U32.div(U32.add(n, U32.sub(LINE(), 1)), LINE()))

type Rep is Type:
  Rep{alu: Array<U32>, k: U32, acc: String}

def rep.put(+k: U32, acc: String, r: Array<U32> & U32) -> Rep:
  (alu, c) = r
  +k1 = U32.inc(k)
  Rep{alu, U32.mul(k1, Bool.to_u32(U32.is_ne(k1, 287))), SCon{Chr{c}, acc}}

def rep.line(m: Nat, s: Rep) -> Rep:
  match m:
    case 0n:
      Rep{alu, k, acc} = s
      Rep{alu, k, SCon{Chr{10}, acc}}
    case 1n+p:
      Rep{alu, +k, acc} = s
      rep.line(p, rep.put(k, acc, alu[k]))

def rep.lines(k: Nat, +todo: U32, s: Rep) -> Rep:
  match k:
    case 0n:
      s
    case 1n+p:
      +m = U32.min(todo, LINE())
      rep.lines(p, U32.sub(todo, m), rep.line(U32.to_nat(m), s))

def rep.acc(r: Rep) -> String:
  Rep{alu, k, acc} = r
  acc

type Two is Type:
  Two{seed: U32, acc: String}

def rnd.two(r: Rnd) -> Two:
  Rnd{t, seed, acc} = r
  Two{seed, acc}

def rnd.acc(r: Rnd) -> String:
  Rnd{t, seed, acc} = r
  acc

def three(+n: U32, r: Two) -> String:
  Two{seed, acc} = r
  +m = U32.mul(n, 5)
  rnd.acc(rnd.lines(nlines(m), m, Rnd{homosapiens(), seed,
    push.str(">THREE Homo sapiens frequency\n", acc)}))

def input(+n: U32) -> String:
  +m1 = U32.mul(n, 2)
  +m2 = U32.mul(n, 3)
  alu = load.str(ALU(), 0, [0 : U32*512n])
  one = rep.acc(rep.lines(nlines(m1), m1, Rep{alu, 0,
    push.str(">ONE Homo sapiens alu\n", SNil{})}))
  two = rnd.two(rnd.lines(nlines(m2), m2, Rnd{iub(), 42,
    push.str(">TWO IUB ambiguity codes\n", one)}))
  String.reverse(three(n, two))

# The regex engine
# ----------------
# The subset the benchmark's patterns use: literal characters (\x escapes
# one), '.', classes [...] and [^...], '*' after an atom, and '|' between
# alternatives (no groups). A pattern is a list of alternatives, each a list
# of items; matching backtracks as Python's re does: alternatives in order,
# '*' greedy, giving back one character at a time.

type Atom is Data:
  AChar{c: U32}
  AAny{}
  AClass{neg: Bool, cs: List<&2, U32>}

type Item is Data:
  Item{a: Atom, star: Bool}

def starred(cur: List<&2, Item>) -> List<&2, Item>:
  match cur:
    case Con{Item{a, s}, t}:
      Item{a, True{}} <> t
    case Nil{}:
      Nil{}

def rev.items(xs: List<&2, Item>, acc: List<&2, Item>) -> List<&2, Item>:
  match xs:
    case Nil{}:
      acc
    case Con{x, t}:
      rev.items(t, x <> acc)

def rev.alts(xs: List<&2, List<&2, Item>>, acc: List<&2, List<&2, Item>>) ->
  List<&2, List<&2, Item>>:
  match xs:
    case Nil{}:
      acc
    case Con{x, t}:
      rev.alts(t, x <> acc)

# parse: cur is the current alternative (last item first), alts the
# finished ones (last first); cls is Some(the class so far) inside [...]
@unsafe def parse(s: String, cur: List<&2, Item>, alts: List<&2, List<&2, Item>>) ->
  List<&2, List<&2, Item>>:
  match s:
    case SNil{}:
      rev.alts(rev.items(cur, Nil{}) <> alts, Nil{})
    case SCon{Chr{124}, t}:
      parse(t, Nil{}, rev.items(cur, Nil{}) <> alts)
    case SCon{Chr{42}, t}:
      parse(t, starred(cur), alts)
    case SCon{Chr{92}, SCon{Chr{c}, t}}:
      parse(t, Item{AChar{c}, False{}} <> cur, alts)
    case SCon{Chr{46}, t}:
      parse(t, Item{AAny{}, False{}} <> cur, alts)
    case SCon{Chr{91}, SCon{Chr{94}, t}}:
      parse.class(t, True{}, Nil{}, cur, alts)
    case SCon{Chr{91}, t}:
      parse.class(t, False{}, Nil{}, cur, alts)
    case SCon{Chr{c}, t}:
      parse(t, Item{AChar{c}, False{}} <> cur, alts)

# the characters of a class, up to its ']'
@unsafe def parse.class(s: String, neg: Bool, cs: List<&2, U32>, cur: List<&2, Item>,
                        alts: List<&2, List<&2, Item>>) -> List<&2, List<&2, Item>>:
  match s:
    case SNil{}:
      parse(SNil{}, Item{AClass{neg, cs}, False{}} <> cur, alts)
    case SCon{Chr{93}, t}:
      parse(t, Item{AClass{neg, cs}, False{}} <> cur, alts)
    case SCon{Chr{c}, t}:
      parse.class(t, neg, c <> cs, cur, alts)

def member(+c: U32, cs: List<&2, U32>) -> Bool:
  match cs:
    case Nil{}:
      False{}
    case Con{x, t}:
      Bool.or(U32.is_eq(x, c), member(c, t))

def atom_ok(a: Atom, +c: U32) -> Bool:
  match a:
    case AChar{x}:
      U32.is_eq(x, c)
    case AAny{}:
      U32.is_ne(c, 10)
    case AClass{neg, cs}:
      Bool.xor(neg, member(c, cs))

# a match: its length and the text after it
type MR is Data:
  NoMatch{}
  Match{len: U32, rest: String}

def longer(r: MR) -> MR:
  match r:
    case NoMatch{}:
      NoMatch{}
    case Match{n, rest}:
      Match{U32.inc(n), rest}

# match the items at the start of s; the recursion is not structural
# (a starred item stays while s shrinks, and gives back): @unsafe
@unsafe def m(items: List<&2, Item>, +s: String) -> MR:
  match items:
    case Nil{}:
      Match{0, s}
    case Con{Item{a, False{}}, rest}:
      m.one(a, rest, s)
    case Con{Item{a, True{}}, rest}:
      m.star(a, rest, s)

@unsafe def m.one(a: Atom, rest: List<&2, Item>, s: String) -> MR:
  match s:
    case SNil{}:
      NoMatch{}
    case SCon{Chr{+c}, t}:
      m.one.at(atom_ok(a, c), rest, t)

@unsafe def m.one.at(ok: Bool, rest: List<&2, Item>, t: String) -> MR:
  match ok:
    case True{}:
      longer(m(rest, t))
    case False{}:
      NoMatch{}

# a* then rest: as many a as possible first, then fewer
@unsafe def m.star(+a: Atom, +rest: List<&2, Item>, +s: String) -> MR:
  match s:
    case SNil{}:
      m(rest, SNil{})
    case SCon{Chr{+c}, t}:
      m.star.at(atom_ok(a, c), a, rest, SCon{Chr{c}, t}, t)

@unsafe def m.star.at(ok: Bool, +a: Atom, +rest: List<&2, Item>, +s: String,
                      t: String) -> MR:
  match ok:
    case True{}:
      m.star.or(longer(m.star(a, rest, t)), rest, s)
    case False{}:
      m(rest, s)

@unsafe def m.star.or(r: MR, rest: List<&2, Item>, +s: String) -> MR:
  match r:
    case NoMatch{}:
      m(rest, s)
    case Match{n, t}:
      Match{n, t}

# the first alternative that matches at the start of s
@unsafe def alts(re: List<&2, List<&2, Item>>, +s: String) -> MR:
  match re:
    case Nil{}:
      NoMatch{}
    case Con{br, more}:
      alts.or(m(br, s), more, s)

@unsafe def alts.or(r: MR, more: List<&2, List<&2, Item>>, +s: String) -> MR:
  match r:
    case NoMatch{}:
      alts(more, s)
    case Match{n, t}:
      Match{n, t}

# findall's count: r is the attempt at s; after a match the search goes on
# from its end (the patterns never match the empty string)
@unsafe def count(+re: List<&2, List<&2, Item>>, r: MR, s: String, +n: U32) -> U32:
  match r:
    case Match{len, +rest}:
      count(re, alts(re, rest), rest, U32.inc(n))
    case NoMatch{}:
      match s:
        case SNil{}:
          n
        case SCon{c, +t}:
          count(re, alts(re, t), t, n)

# sub: the text with every match replaced by rep; the output is built
# last character first
@unsafe def sub(+re: List<&2, List<&2, Item>>, +rep: String, r: MR, s: String,
                acc: String) -> String:
  match r:
    case Match{len, +rest}:
      sub(re, rep, alts(re, rest), rest, push.str(rep, acc))
    case NoMatch{}:
      match s:
        case SNil{}:
          String.reverse(acc)
        case SCon{c, +t}:
          sub(re, rep, alts(re, t), t, SCon{c, acc})

@unsafe def regex(p: String) -> List<&2, List<&2, Item>>:
  parse(p, Nil{}, Nil{})

@unsafe def findall(p: String, +s: String) -> U32:
  +re = regex(p)
  count(re, alts(re, s), s, 0)

@unsafe def replace(p: String, rep: String, +s: String) -> String:
  +re = regex(p)
  sub(re, rep, alts(re, s), s, "")

# The benchmark
# -------------

def VARIANTS() -> List<&2, String>:
  ["agggtaaa|tttaccct", "[cgt]gggtaaa|tttaccc[acg]",
   "a[act]ggtaaa|tttacc[agt]t", "ag[act]gtaaa|tttac[agt]ct",
   "agg[act]taaa|ttta[agt]cct", "aggg[acg]aaa|ttt[cgt]ccct",
   "agggt[cgt]aa|tt[acg]accct", "agggta[cgt]a|t[acg]taccct",
   "agggtaa[cgt]|[acg]ttaccct"]

@unsafe def variants(vs: List<&2, String>, +seq: String) -> String:
  match vs:
    case Nil{}:
      ""
    case Con{+v, t}:
      v ++ " " ++ U32.show(findall(v, seq)) ++ "\n" ++ variants(t, seq)

# the substitutions, in the reference's order
@unsafe def substs(seq: String) -> String:
  s1 = replace("tHa[Nt]", "<4>", seq)
  s2 = replace("aND|caN|Ha[DS]|WaS", "<3>", s1)
  s3 = replace("a[NSt]|BY", "<2>", s2)
  s4 = replace("<[^>]*>", "|", s3)
  replace("\\|[^|][^|]*\\|", "-", s4)

@unsafe def run(+ilen: Nat, +seq: String) -> String:
  variants(VARIANTS(), seq) ++ "\n" ++ Nat.show(ilen) ++ "\n"
    ++ Nat.show(String.length(seq)) ++ "\n"
    ++ Nat.show(String.length(substs(seq))) ++ "\n"

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : U32 = U32.from_nat(Nat.mul(250000n, List.length(&1, String, args)))
    +text : String = input(n)
    IO.write(run(String.length(text), replace(">.*\n|\n", "", text)))
