# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of benchmarksgame-team/benchmarksgame @ 40296663ed,
# public/download/benchmarksgame-sourcecode.zip, regexredux/regexredux.python3
# (Dominique Wahli's, Ahmad Syukri's and Justin Peel's Python program), with
# a small regex engine on bytes written here in Bend; deviations in
# clbg/README.md.
# Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause, for the program it ports).
#
# regex-redux: read fasta's output from the file named by the first
# argument (clbg/inputs.sh makes it) with byte-words into an Array<U32>,
# four bytes a word; delete its header lines and newlines with the regex
# >.*\n|\n, count the matches of nine patterns of DNA variants, apply five
# substitutions of IUB codes in turn, and print the counts and the three
# lengths. Every text (the input, the cleaned sequence, each substitution's
# result) is a packed byte array, as the references' strings are byte
# buffers; the engine reads it a byte at a time and each substitution
# writes a new one.
# Usage, as the reference's stdin: regex-redux FILE (fasta 1000000).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

# The regex engine
# ----------------
# The subset the benchmark's patterns use: literal bytes (\x escapes one),
# '.', classes [...] and [^...], '*' after an atom, and '|' between
# alternatives (no groups). A pattern is a list of alternatives, each a list
# of items; matching backtracks as Python's re does: alternatives in order,
# '*' greedy, giving back one byte at a time. A pattern also has a table of
# the bytes a match can start with (sre's charset prefix check): the
# search tries a match only where the text has one of them.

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
# finished ones (last first)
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

# the bytes of a class, up to its ']'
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

# The first-byte table: 256 entries, 1 where a match may start
def ft.all(f: Nat, +i: U32, +a: Atom, t: Array<U32>) -> Array<U32>:
  match f:
    case 0n:
      t
    case 1n+k:
      ft.all(k, (i + 1 : U32), a, Array.set(U32, t, i, Bool.to_u32(atom_ok(a, i))))

def ft.or(f: Nat, +i: U32, +a: Atom, r: Array<U32> & U32) -> Array<U32>:
  match f:
    case 0n:
      (t, x) = r
      t
    case 1n+k:
      (t, +x) = r
      +j = (i + 1 : U32)
      ft.or(k, j, a, Array.get(U32, Array.set(U32, t, i, (x .|. Bool.to_u32(atom_ok(a, i)) : U32)), j))

def ft.alt(t: Array<U32>, br: List<&2, Item>) -> Array<U32>:
  match br:
    case Con{Item{a, False{}}, rest}:
      ft.or(256n, 0, a, Array.get(U32, t, 0))
    case _:
      ft.all(256n, 0, AAny{}, ft.all(256n, 0, AChar{10}, t))

def ft(re: List<&2, List<&2, Item>>, t: Array<U32>) -> Array<U32>:
  match re:
    case Nil{}:
      t
    case Con{br, more}:
      ft(more, ft.alt(t, br))

type Re is Data:
  Re{alts: List<&2, List<&2, Item>>}

@unsafe def regex(p: String) -> Re:
  Re{parse(p, Nil{}, Nil{})}

# Matching
# --------
# t is the text, n its length; a match at p ends at e

type R is Type:
  Hit{t: Array<U32>, e: U32}
  Miss{t: Array<U32>}

@unsafe def m.one.at(ok: Bool, rest: List<&2, Item>, t: Array<U32>, +p: U32, +n: U32) -> R:
  match ok:
    case True{}:
      m(rest, t, (p + 1 : U32), n)
    case False{}:
      Miss{t}

@unsafe def m.one.got(a: Atom, rest: List<&2, Item>, +p: U32, +n: U32, r: Array<U32> & U32) -> R:
  (t, +b) = r
  m.one.at(atom_ok(a, b), rest, t, p, n)

@unsafe def m.one(in: Bool, a: Atom, rest: List<&2, Item>, t: Array<U32>, +p: U32, +n: U32) -> R:
  match in:
    case True{}:
      m.one.got(a, rest, p, n, W.byte_at(t, p))
    case False{}:
      Miss{t}

# the text and whether byte p is below n and an a
type AB is Type:
  AB{t: Array<U32>, ok: Bool}

def rd.b(+a: Atom, r: Array<U32> & U32) -> AB:
  (t, +b) = r
  AB{t, atom_ok(a, b)}

def rd.at(+a: Atom, t: Array<U32>, +p: U32, in: Bool) -> AB:
  match in:
    case True{}:
      rd.b(a, W.byte_at(t, p))
    case False{}:
      AB{t, False{}}

def rd(+a: Atom, t: Array<U32>, +p: U32, +n: U32) -> AB:
  rd.at(a, t, p, (p < n : U32))

# the end of the run of a's from p (r: whether byte p is one)
def runof(f: Nat, +a: Atom, +p: U32, +n: U32, r: AB) -> Array<U32> & U32:
  match f r:
    case 1n+k AB{t, True{}}:
      runof(k, a, (p + 1 : U32), n, rd(a, t, (p + 1 : U32), n))
    case _ AB{t, ok}:
      (t, p)

# rest at q, then at q - 1, ... down to p (a* giving back one at a time)
@unsafe def back(+rest: List<&2, Item>, +p: U32, +n: U32, +q: U32, r: R) -> R:
  match r:
    case Hit{t, e}:
      Hit{t, e}
    case Miss{t}:
      back.at(rest, p, n, q, t, (p < q : U32))

@unsafe def back.at(+rest: List<&2, Item>, +p: U32, +n: U32, +q: U32, t: Array<U32>, more: Bool) -> R:
  match more:
    case True{}:
      +q1 = (q - 1 : U32)
      back(rest, p, n, q1, m(rest, t, q1, n))
    case False{}:
      Miss{t}

@unsafe def m.star(+rest: List<&2, Item>, +p: U32, +n: U32, r: Array<U32> & U32) -> R:
  (t, +q) = r
  back(rest, p, n, q, m(rest, t, q, n))

# match the items at p
@unsafe def m(items: List<&2, Item>, t: Array<U32>, +p: U32, +n: U32) -> R:
  match items:
    case Nil{}:
      Hit{t, p}
    case Con{Item{a, False{}}, rest}:
      m.one((p < n : U32), a, rest, t, p, n)
    case Con{Item{+a, True{}}, rest}:
      m.star(rest, p, n, runof(U32.to_nat((n - p : U32)), a, p, n, rd(a, t, p, n)))

# the first alternative that matches at p
@unsafe def alts(re: List<&2, List<&2, Item>>, t: Array<U32>, +p: U32, +n: U32) -> R:
  match re:
    case Nil{}:
      Miss{t}
    case Con{br, more}:
      alts.or(m(br, t, p, n), more, p, n)

@unsafe def alts.or(r: R, more: List<&2, List<&2, Item>>, +p: U32, +n: U32) -> R:
  match r:
    case Hit{t, e}:
      Hit{t, e}
    case Miss{t}:
      alts(more, t, p, n)

@unsafe def re.at(+re: Re, t: Array<U32>, +p: U32, +n: U32) -> R:
  Re{br} = re
  alts(br, t, p, n)

def ft.of(+re: Re) -> Array<U32>:
  Re{br} = re
  ft(br, Array.new(U32, 8n, 0))

# findall's count
# ---------------
# a match is tried at p when the text's byte there can start one; after a
# match the search goes on from its end (no pattern matches the empty
# string). more: p < n.

type CS is Type:
  CS{t: Array<U32>, ft: Array<U32>, p: U32, k: U32, more: Bool}

def cnt.hit(ft: Array<U32>, +p: U32, +n: U32, +k: U32, r: R) -> CS:
  match r:
    case Hit{t, +e}:
      CS{t, ft, e, (k + 1 : U32), (e < n : U32)}
    case Miss{t}:
      CS{t, ft, (p + 1 : U32), k, ((p + 1) < n : U32)}

def cnt.try(+re: Re, t: Array<U32>, ft: Array<U32>, +p: U32, +n: U32, +k: U32, cand: Bool) -> CS:
  match cand:
    case True{}:
      cnt.hit(ft, p, n, k, re.at(re, t, p, n))
    case False{}:
      CS{t, ft, (p + 1 : U32), k, ((p + 1) < n : U32)}

def cnt.ft(+re: Re, t: Array<U32>, +p: U32, +n: U32, +k: U32, r: Array<U32> & U32) -> CS:
  (ft, +x) = r
  cnt.try(re, t, ft, p, n, k, U32.is_ne(x, 0))

def cnt.b(+re: Re, ft: Array<U32>, +p: U32, +n: U32, +k: U32, r: Array<U32> & U32) -> CS:
  (t, +b) = r
  cnt.ft(re, t, p, n, k, Array.get(U32, ft, b))

type TC is Type:
  TC{t: Array<U32>, k: U32}

def cnt(f: Nat, +re: Re, +n: U32, s: CS) -> TC:
  match f s:
    case 1n+q CS{t, ft, +p, +k, True{}}:
      cnt(q, re, n, cnt.b(re, ft, p, n, k, W.byte_at(t, p)))
    case _ CS{t, ft, p, k, more}:
      TC{t, k}

# the number of matches of re in the n bytes of t, and t
def count(+re: Re, t: Array<U32>, +n: U32) -> TC:
  cnt(U32.to_nat(n), re, n, CS{t, ft.of(re), 0, 0, (0 < n : U32)})

# sub
# ---
# the text with every match replaced by rep, written into a new packed
# array: acc holds the c bytes (below 4) of output word wp so far, in its
# low lanes, and goes into the array at every byte (a store, no branch)

type OB is Type:
  OB{o: Array<U32>, acc: U32, c: U32, wp: U32}

def ob.put(ob: OB, +b: U32) -> OB:
  OB{o, +acc, +c, +wp} = ob
  +a1 = (acc .|. U32.shln(b, U32.to_nat((c << 3n : U32))) : U32)
  +full = ((c + 1) >> 2n : U32)
  OB{Array.set(U32, o, wp, a1), (a1 * (1 - full) : U32), ((c + 1) .&. 3 : U32), (wp + full : U32)}

def ob.str(s: String, ob: OB) -> OB:
  match s:
    case SNil{}:
      ob
    case SCon{Chr{+c}, t}:
      ob.str(t, ob.put(ob, c))

type SS is Type:
  SS{t: Array<U32>, ft: Array<U32>, ob: OB, p: U32, more: Bool}

def sb.hit(ft: Array<U32>, +rep: String, +b: U32, +p: U32, +n: U32, ob: OB, r: R) -> SS:
  match r:
    case Hit{t, +e}:
      SS{t, ft, ob.str(rep, ob), e, (e < n : U32)}
    case Miss{t}:
      SS{t, ft, ob.put(ob, b), (p + 1 : U32), ((p + 1) < n : U32)}

def sb.try(+re: Re, +rep: String, t: Array<U32>, ft: Array<U32>, ob: OB, +b: U32, +p: U32,
           +n: U32, cand: Bool) -> SS:
  match cand:
    case True{}:
      sb.hit(ft, rep, b, p, n, ob, re.at(re, t, p, n))
    case False{}:
      SS{t, ft, ob.put(ob, b), (p + 1 : U32), ((p + 1) < n : U32)}

def sb.ft(+re: Re, +rep: String, t: Array<U32>, ob: OB, +b: U32, +p: U32, +n: U32,
          r: Array<U32> & U32) -> SS:
  (ft, +x) = r
  sb.try(re, rep, t, ft, ob, b, p, n, U32.is_ne(x, 0))

def sb.b(+re: Re, +rep: String, ft: Array<U32>, ob: OB, +p: U32, +n: U32,
         r: Array<U32> & U32) -> SS:
  (t, +b) = r
  sb.ft(re, rep, t, ob, b, p, n, Array.get(U32, ft, b))

def sb(f: Nat, +re: Re, +rep: String, +n: U32, s: SS) -> Array<U32> & U32:
  match f s:
    case 1n+q SS{t, ft, ob, +p, True{}}:
      sb(q, re, rep, n, sb.b(re, rep, ft, ob, p, n, W.byte_at(t, p)))
    case _ SS{t, ft, OB{o, acc, +c, +wp}, p, more}:
      (o, ((wp << 2n) + c : U32))

def sub.re(+re: Re, +rep: String, t: Array<U32>, +n: U32) -> Array<U32> & U32:
  # a replacement is at most 3 bytes and a match at least 1: room for 3 n
  o = Array.new(U32, W.depth_for((((n >> 2n) * 3) + 16 : U32)), 0)
  sb(U32.to_nat(n), re, rep, n, SS{t, ft.of(re), OB{o, 0, 0, 0}, 0, (0 < n : U32)})

# Python's re.sub(p, rep, text): the new text and its length
@unsafe def sub(p: String, +rep: String, r: Array<U32> & U32) -> Array<U32> & U32:
  (t, +n) = r
  sub.re(regex(p), rep, t, n)

# The benchmark
# -------------

def VARIANTS() -> List<&2, String>:
  ["agggtaaa|tttaccct", "[cgt]gggtaaa|tttaccc[acg]",
   "a[act]ggtaaa|tttacc[agt]t", "ag[act]gtaaa|tttac[agt]ct",
   "agg[act]taaa|ttta[agt]cct", "aggg[acg]aaa|ttt[cgt]ccct",
   "agggt[cgt]aa|tt[acg]accct", "agggta[cgt]a|t[acg]taccct",
   "agggtaa[cgt]|[acg]ttaccct"]

type TS is Type:
  TS{t: Array<U32>, out: String}

def var.got(+v: String, out: String, r: TC) -> TS:
  TC{t, +k} = r
  TS{t, out ++ v ++ " " ++ U32.show(k) ++ "\n"}

@unsafe def var.one(+v: String, +n: U32, s: TS) -> TS:
  TS{t, out} = s
  var.got(v, out, count(regex(v), t, n))

# each variant and the number of its matches, a line each
@unsafe def variants(vs: List<&2, String>, +n: U32, s: TS) -> TS:
  match vs:
    case Nil{}:
      s
    case Con{+v, rest}:
      variants(rest, n, var.one(v, n, s))

# the substitutions, in the reference's order
@unsafe def substs(r: Array<U32> & U32) -> Array<U32> & U32:
  sub("\\|[^|][^|]*\\|", "-", sub("<[^>]*>", "|", sub("a[NSt]|BY", "<2>",
    sub("aND|caN|Ha[DS]|WaS", "<3>", sub("tHa[Nt]", "<4>", r)))))

def run.s(+ilen: U32, +clen: U32, out: String, r: Array<U32> & U32) -> String:
  (t, +n) = r
  out ++ "\n" ++ U32.show(ilen) ++ "\n" ++ U32.show(clen) ++ "\n" ++ U32.show(n) ++ "\n"

@unsafe def run.v(+ilen: U32, +clen: U32, r: TS) -> String:
  TS{t, out} = r
  run.s(ilen, clen, out, substs((t, clen)))

@unsafe def run.c(+ilen: U32, r: Array<U32> & U32) -> String:
  (t, +clen) = r
  run.v(ilen, clen, variants(VARIANTS(), clen, TS{t, ""}))

@unsafe def run(r: Array<U32> & U32) -> String:
  (t, +ilen) = r
  run.c(ilen, sub(">.*\n|\n", "", (t, ilen)))

# argv[i]: IO.args() starts with the program's own path
def arg(i: Nat, args: List<String>) -> String:
  match i args:
    case 0n x <> t:
      x
    case 1n+k x <> t:
      arg(k, t)
    case _ Nil{}:
      ""

@unsafe def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    text : Array<U32> & U32 <- WIO.read(arg(1n, args))
    IO.write(run(text))
