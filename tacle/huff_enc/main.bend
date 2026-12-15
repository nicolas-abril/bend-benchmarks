# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's huff_enc (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/huff_enc/huff_enc.c), David Bourgin's Huffman encoder
# codhuff.c (1994); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is (c) David Bourgin 1994,
# used under his conditions (LICENSES/tacle-huffman-Bourgin).
#
# huff_enc: Huffman-encode TACLeBench's 600-character text, RUNS times, the
# text rotated by k characters on run k (mod 600): count the bytes, make a
# leaf per byte (weight, heap slot), sort them by weight and link the two
# lightest into an inner node until one tree is left, sorting the list again
# after each link (the C sorts its table with its own quicksort; here a merge
# sort, equal weights ordered by heap slot); read the codes off the tree;
# write the header (which bytes occur, each code's length and code) and the
# text's codes, then the end mark's. Prints the run count and the byte count
# and FNV-1a hash of all the output. RUNS is 32,000 times the number of
# command-line words.

import Base

# Huffman trees
# -------------

# a tree of the C's heap: every node holds its weight and its heap index (a
# leaf's is its byte, 0 .. 255, or 256 for the end mark; an inner node's,
# the C's fictive node, 257 on in the order they are made)
type Tree is Data:
  Leaf{weight: U32, id: U32}
  Node{weight: U32, id: U32, left: Tree, right: Tree}

def weight(t: Tree) -> U32:
  match t:
    case Leaf{w, _}:
      w
    case Node{w, _, _, _}:
      w

def id(t: Tree) -> U32:
  match t:
    case Leaf{_, i}:
      i
    case Node{_, i, _, _}:
      i

# the C's occurrence table is sorted by decreasing weight and taken from its
# end; the list holds it reversed: increasing weight, equal weights by
# decreasing heap index (C: unordered, see README)
def before.at(+wa: U32, +wb: U32, +ia: U32, +ib: U32) -> Bool:
  U32.is_lt(wa, wb) || (U32.is_eq(wa, wb) && U32.is_gt(ia, ib))

# a goes before b
def before(+a: Tree, +b: Tree) -> Bool:
  before.at(weight(a), weight(b), id(a), id(b))

# Sorting (C: its own quicksort, huff_enc_qsort; here a merge sort)
# ------------------------------------------------------------------

def halves.cons(a: Tree, b: Tree, p: List<&2, Tree> & List<&2, Tree>) ->
  List<&2, Tree> & List<&2, Tree>:
  (l, r) = p
  (a <> l, b <> r)

def halves(xs: List<&2, Tree>) -> List<&2, Tree> & List<&2, Tree>:
  match xs:
    case Con{a, Con{b, rest}}:
      halves.cons(a, b, halves(rest))
    case xs:
      (xs, [])

@unsafe def merge.go(bfirst: Bool, +a: Tree, as: List<&2, Tree>, +b: Tree,
                     bs: List<&2, Tree>) -> List<&2, Tree>:
  match bfirst:
    case True{}:
      match bs:
        case Nil{}:
          b <> (a <> as)
        case Con{+b2, bs2}:
          b <> merge.go(before(b2, a), a, as, b2, bs2)
    case False{}:
      match as:
        case Nil{}:
          a <> (b <> bs)
        case Con{+a2, as2}:
          a <> merge.go(before(b, a2), a2, as2, b, bs)

@unsafe def merge(xs: List<&2, Tree>, ys: List<&2, Tree>) -> List<&2, Tree>:
  match xs ys:
    case Con{+a, as} Con{+b, bs}:
      merge.go(before(b, a), a, as, b, bs)
    case Con{a, as} Nil{}:
      a <> as
    case Nil{} ys:
      ys

@unsafe def sort(xs: List<&2, Tree>) -> List<&2, Tree>:
  match xs:
    case Con{a, Con{b, rest}}:
      sort.pair(halves.cons(a, b, halves(rest)))
    case xs:
      xs

@unsafe def sort.pair(p: List<&2, Tree> & List<&2, Tree>) -> List<&2, Tree>:
  (l, r) = p
  merge(sort(l), sort(r))

# huff_enc_build_tree_encoding
# ----------------------------

# the 257 leaves, heap slots 0 .. 256, weights from cnt (slot 256: 1)
@unsafe def leaves(n: Nat, +i: U32, cnt: Array<U32>, acc: List<&2, Tree>) ->
  Array<U32> & List<&2, Tree>:
  match n:
    case 0n:
      (cnt, Leaf{1, 256} <> acc)
    case 1n+p:
      leaves.at(p, i, Array.get(U32, cnt, i), acc)

@unsafe def leaves.at(p: Nat, +i: U32, r: Array<U32> & U32, acc: List<&2, Tree>) ->
  Array<U32> & List<&2, Tree>:
  (cnt, +w) = r
  leaves(p, (i + 1 : U32), cnt, Leaf{w, i} <> acc)

# drop the bytes that do not occur (at the list's front once sorted)
@unsafe def present(xs: List<&2, Tree>) -> List<&2, Tree>:
  match xs:
    case Con{+t, rest}:
      present.at(U32.is_zero(weight(t)), t, rest)
    case Nil{}:
      []

@unsafe def present.at(zero: Bool, t: Tree, rest: List<&2, Tree>) -> List<&2, Tree>:
  match zero:
    case True{}:
      present(rest)
    case False{}:
      t <> rest

# link the two lightest into a fictive node (heap slot next), sort again
@unsafe def link(xs: List<&2, Tree>, +next: U32) -> Tree:
  match xs:
    case Con{+a, Con{+b, rest}}:
      link(sort(Node{(weight(a) + weight(b) : U32), next, a, b} <> rest), (next + 1 : U32))
    case Con{t, Nil{}}:
      t
    case Nil{}:
      Leaf{0, 256}

# Output (C: huff_enc_write_byte into huff_enc_output; here each byte goes
# into a running FNV-1a hash and a count)
# ------------------------------------------------------------------------

# the byte being filled (C: huff_enc_val_to_write), its bit count
# (huff_enc_byte_nb_to_write), the hash and the byte count
type W is Data:
  W{val: U32, nb: U32, h: U32, n: U32}

def emit(+b: U32, +h: U32, +n: U32) -> W:
  W{0, 0, (U32.xor(h, b) * 16777619 : U32), (n + 1 : U32)}

def bit.at(full: Bool, +v: U32, +nb: U32, +h: U32, +n: U32) -> W:
  match full:
    case True{}:
      emit(v, h, n)
    case False{}:
      W{v, (nb + 1 : U32), h, n}

# one bit into the byte being filled; the eighth writes it
def bit(+b: U32, w: W) -> W:
  W{+v, +nb, +h, +n} = w
  bit.at(U32.is_eq(nb, 7), U32.and(U32.or(U32.shl(v), b), 255), nb, h, n)

# huff_enc_write_bin_val: the low n bits of v, the highest first
def bits(+n: Nat, +v: U32, w: W) -> W:
  match n:
    case 0n:
      w
    case 1n+p:
      bits(p, v, bit(U32.and(U32.shrn(v, p), 1), w))

def fill.at(empty: Bool, +v: U32, +nb: U32, +h: U32, +n: U32) -> W:
  match empty:
    case True{}:
      W{v, nb, h, n}
    case False{}:
      emit(U32.and(U32.shln(v, U32.to_nat((8 - nb : U32))), 255), h, n)

# huff_enc_fill_encoding: the last byte, padded with zeros
def fill(w: W) -> W:
  W{+v, +nb, +h, +n} = w
  fill.at(U32.is_zero(nb), v, nb, h, n)

# The state of a run
# ------------------

# the text (a byte a slot), the code and the code length of each of the 257
# symbols (C: huff_enc_t_bin_val codes_table[257], a code of up to 256 bits;
# here a U32, see README), and the output
type St is Type:
  St{text: Array<U32>, code: Array<U32>, len: Array<U32>, w: W}

def sbits(n: Nat, +v: U32, st: St) -> St:
  St{text, cs, ls, w} = st
  St{text, cs, ls, bits(n, v, w)}

def lenof.fin(text: Array<U32>, cs: Array<U32>, w: W, r: Array<U32> & U32) -> St & U32:
  (ls, +l) = r
  (St{text, cs, ls, w}, l)

def lenof(+i: U32, st: St) -> St & U32:
  St{text, cs, ls, w} = st
  lenof.fin(text, cs, w, Array.get(U32, ls, i))

def put.w(+c: U32, text: Array<U32>, cs: Array<U32>, w: W, r: Array<U32> & U32) -> St:
  (ls, +l) = r
  St{text, cs, ls, bits(U32.to_nat(l), c, w)}

def put.l(+i: U32, text: Array<U32>, ls: Array<U32>, w: W, r: Array<U32> & U32) -> St:
  (cs, +c) = r
  put.w(c, text, cs, w, Array.get(U32, ls, i))

# huff_enc_write_bin_val(codes_table[i])
def put(+i: U32, st: St) -> St:
  St{text, cs, ls, w} = st
  put.l(i, text, ls, w, Array.get(U32, cs, i))

# huff_enc_encode_codes_table: a left branch adds a 1, a right one a 0
def codes(t: Tree, +c: U32, +l: U32, st: St) -> St:
  match t:
    case Leaf{_, +b}:
      St{text, cs, ls, w} = st
      St{text, Array.set(U32, cs, b, c), Array.set(U32, ls, b, l), w}
    case Node{_, _, left, right}:
      codes(right, (c * 2 : U32), (l + 1 : U32), codes(left, (c * 2 + 1 : U32), (l + 1 : U32), st))

# huff_enc_write_header
# ---------------------

# how many of the bytes 0 .. 255 have a code
@unsafe def npres(n: Nat, +i: U32, +acc: U32, st: St) -> St & U32:
  match n:
    case 0n:
      (st, acc)
    case 1n+p:
      npres.at(p, i, acc, lenof(i, st))

@unsafe def npres.at(p: Nat, +i: U32, +acc: U32, r: St & U32) -> St & U32:
  (st, +l) = r
  npres(p, (i + 1 : U32), (acc + Bool.pick(U32, U32.is_zero(l), 0, 1) : U32), st)

def pbytes.put(z: Bool, +j: U32, st: St) -> St:
  match z:
    case True{}:
      st
    case False{}:
      sbits(8n, j, st)

# fewer than 32 bytes: each present byte in 8 bits
@unsafe def pbytes(n: Nat, +j: U32, st: St) -> St:
  match n:
    case 0n:
      st
    case 1n+p:
      pbytes.at(p, j, lenof(j, st))

@unsafe def pbytes.at(p: Nat, +j: U32, r: St & U32) -> St:
  (st, +l) = r
  pbytes(p, (j + 1 : U32), pbytes.put(U32.is_zero(l), j, st))

# else: one presence bit for each of the 256 bytes
@unsafe def pbits(n: Nat, +j: U32, st: St) -> St:
  match n:
    case 0n:
      st
    case 1n+p:
      pbits.at(p, j, lenof(j, st))

@unsafe def pbits.at(p: Nat, +j: U32, r: St & U32) -> St:
  (st, +l) = r
  pbits(p, (j + 1 : U32), sbits(1n, Bool.pick(U32, U32.is_zero(l), 0, 1), st))

def first.at(small: Bool, +i: U32, st: St) -> St:
  match small:
    case True{}:
      pbytes(256n, 0, sbits(5n, (i - 1 : U32), sbits(1n, 0, st)))
    case False{}:
      pbits(256n, 0, sbits(1n, 1, st))

def first(r: St & U32) -> St:
  (st, +i) = r
  first.at(U32.is_lt(i, 32), i, st)

def lens.put(+i: U32, +l: U32, short: Bool, st: St) -> St:
  match short:
    case True{}:
      put(i, sbits(5n, (l - 1 : U32), sbits(1n, 0, st)))
    case False{}:
      put(i, sbits(8n, (l - 1 : U32), sbits(1n, 1, st)))

def lens.at(z: Bool, +i: U32, +l: U32, st: St) -> St:
  match z:
    case True{}:
      st
    case False{}:
      lens.put(i, l, U32.is_lt(l, 33), st)

# second part: each symbol's code length (in 5 bits below 33, else 8) and code
@unsafe def lens(n: Nat, +i: U32, st: St) -> St:
  match n:
    case 0n:
      st
    case 1n+p:
      lens.go(p, i, lenof(i, st))

@unsafe def lens.go(p: Nat, +i: U32, r: St & U32) -> St:
  (st, +l) = r
  lens(p, (i + 1 : U32), lens.at(U32.is_zero(l), i, l, st))

def header(st: St) -> St:
  lens(257n, 0, first(npres(256n, 0, 0, st)))

# Reading the text, rotated by k: byte p of the run is text[(k + p) mod 600]
# --------------------------------------------------------------------------

def LEN() -> U32:
  600

def at(+k: U32, +p: U32) -> U32:
  +s = (k + p : U32)
  Bool.pick(U32, U32.is_lt(s, LEN()), s, (s - LEN() : U32))

# count the bytes (C: occurrences_table[i]->weight++)
@unsafe def count(n: Nat, +k: U32, +p: U32, text: Array<U32>, cnt: Array<U32>) -> Array<U32> & Array<U32>:
  match n:
    case 0n:
      (text, cnt)
    case 1n+q:
      count.at(q, k, p, cnt, Array.get(U32, text, at(k, p)))

@unsafe def count.at(q: Nat, +k: U32, +p: U32, cnt: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (text, +b) = r
  count.inc(q, k, p, b, text, Array.get(U32, cnt, b))

@unsafe def count.inc(q: Nat, +k: U32, +p: U32, +b: U32, text: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cnt, +c) = r
  count(q, k, (p + 1 : U32), text, Array.set(U32, cnt, b, (c + 1 : U32)))

# encode the text, byte after byte
@unsafe def data(n: Nat, +k: U32, +p: U32, st: St) -> St:
  match n:
    case 0n:
      st
    case 1n+q:
      St{text, cs, ls, w} = st
      data.at(q, k, p, cs, ls, w, Array.get(U32, text, at(k, p)))

@unsafe def data.at(q: Nat, +k: U32, +p: U32, cs: Array<U32>, ls: Array<U32>, w: W, r: Array<U32> & U32) -> St:
  (text, +b) = r
  data(q, k, (p + 1 : U32), put(b, St{text, cs, ls, w}))

# huff_enc_main
# -------------

def run.fin(st: St) -> Array<U32> & W:
  St{text, _, _, w} = st
  (text, w)

def St.fill(st: St) -> St:
  St{text, cs, ls, w} = st
  St{text, cs, ls, fill(w)}

def run.tree(+k: U32, text: Array<U32>, w: W, r: Array<U32> & List<&2, Tree>) -> Array<U32> & W:
  (_, xs) = r
  st = codes(link(present(sort(xs)), 257), 0, 0, St{text, Array.new(U32, 9n, 0), Array.new(U32, 9n, 0), w})
  run.fin(St.fill(put(256, data(600n, k, 0, header(st)))))

def run.cnt(+k: U32, w: W, r: Array<U32> & Array<U32>) -> Array<U32> & W:
  (text, cnt) = r
  run.tree(k, text, w, leaves(256n, 0, cnt, []))

# one compression of the text rotated by k, from a fresh writer
def run(+k: U32, text: Array<U32>, w: W) -> Array<U32> & W:
  W{_, _, +h, +n} = w
  run.cnt(k, W{0, 0, h, n}, count(600n, k, 0, text, Array.new(U32, 9n, 0)))

@unsafe def runs(n: Nat, +k: U32, text: Array<U32>, w: W) -> W:
  match n:
    case 0n:
      w
    case 1n+p:
      runs.at(p, k, run(k, text, w))

@unsafe def runs.at(p: Nat, +k: U32, r: Array<U32> & W) -> W:
  (text, w) = r
  runs(p, Bool.pick(U32, U32.is_eq((k + 1 : U32), LEN()), 0, (k + 1 : U32)), text, w)

def plaintext() -> String:
  "You are doubtless asking \"How can I reduce the data size without losing some informations?\". It's easy to answer to this question. I'll only take an example. I'm sure you have heard about the morse. This system established in the 19th century use a scheme very close to the huffman one. In the morse you encode the letters to transmit with two kinds of signs. If you encode these two sign possibilities in one bit, the symbol 'e' is transmitted in a single bit and the symbols 'y' and 'z' need four bits. Look at the symbols in the text you are reading, you'll fast understand the compression ratio..."

# the text's bytes into an array from slot i
def load(s: String, +i: U32, a: Array<U32>) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{c, t}:
      load(t, (i + 1 : U32), Array.set(U32, a, i, Char.to_u32(c)))

def report(+r: U32, w: W) -> String:
  W{_, _, +h, +n} = w
  "runs " ++ U32.show(r) ++ "\nbytes " ++ U32.show(n) ++ "\nhash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(32000n, List.length(&1, String, args))
    IO.print(report(U32.from_nat(r), runs(r, 0, load(plaintext(), 0, Array.new(U32, 10n, 0)), W{0, 0, 2166136261, 0})))
