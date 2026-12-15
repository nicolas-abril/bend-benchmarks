# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's huff_dec (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/huff_dec/huff_dec.c), David Bourgin's Huffman decoder
# dcodhuff.c (1994); deviations in tacle/README.md.
# Licence: MIT for this port; the program it ports is (c) David Bourgin 1994,
# used under his conditions (LICENSES/tacle-huffman-Bourgin).
#
# huff_dec: decode TACLeBench's 419 encoded bytes (its 600-character text)
# RUNS times: read the header (which bytes occur, each code's length and
# code), build the decoding tree by inserting each code as a path from the
# root, then walk the tree from the root by the input's bits to a leaf, write
# its byte and start again, until the end mark. Prints the run count and the
# byte count and FNV-1a hash of all the output. RUNS is 48,000 times the
# number of command-line words.

import Base

# The decoding tree: Empty only while the tree is built (the codes form a
# complete prefix code, so none is left); a leaf holds a byte, or 256 for the
# end mark (C: one struct, byte 257 marking an inner node)
type Tree is Data:
  Empty{}
  Leaf{byte: U32}
  Node{left: Tree, right: Tree}

# The bit reader (C: huff_dec_input_pos, huff_dec_byte_nb_to_read and
# huff_dec_val_to_read) and the encoded bytes, a byte a slot
type Rd is Type:
  Rd{data: Array<U32>, pos: U32, nb: U32, val: U32}

def LEN() -> U32:
  419

def read1.byte(+pos: U32, r: Array<U32> & U32) -> Rd & U32:
  (data, +b) = r
  (Rd{data, (pos + 1 : U32), 7, b}, U32.and(U32.shrn(b, 7n), 1))

def read1.at(empty: Bool, data: Array<U32>, +pos: U32, +nb: U32, +val: U32) -> Rd & U32:
  match empty:
    case False{}:
      (Rd{data, pos, (nb - 1 : U32), val}, U32.and(U32.shrn(val, U32.to_nat((nb - 1 : U32))), 1))
    case True{}:
      read1.byte(pos, Array.get(U32, data, pos))

# huff_dec_read_code_1_bit
def read1(rd: Rd) -> Rd & U32:
  Rd{data, +pos, +nb, +val} = rd
  read1.at(U32.is_zero(nb), data, pos, nb, val)

@unsafe def fill.byte(p: Nat, +pos: U32, +nb: U32, +val: U32, r: Array<U32> & U32) -> Rd:
  (data, +b) = r
  fill(p, Rd{data, (pos + 1 : U32), (nb + 8 : U32), (U32.shln(val, 8n) + b : U32)})

@unsafe def fill.at(p: Nat, go: Bool, data: Array<U32>, +pos: U32, +nb: U32, +val: U32) -> Rd:
  match go:
    case False{}:
      Rd{data, pos, nb, val}
    case True{}:
      fill.byte(p, pos, nb, val, Array.get(U32, data, pos))

# while fewer than 9 bits are buffered and bytes are left, buffer a byte
@unsafe def fill(c: Nat, rd: Rd) -> Rd:
  match c:
    case 0n:
      rd
    case 1n+p:
      Rd{data, +pos, +nb, +val} = rd
      fill.at(p, U32.is_lt(nb, 9) && U32.is_lt(pos, LEN()), data, pos, nb, val)

@unsafe def readn.at(c: Nat, ge: Bool, +i: U32, +res: U32, data: Array<U32>, +pos: U32, +nb: U32, +val: U32) -> Rd & U32:
  match ge:
    case True{}:
      readn(c, (i - nb : U32), (U32.shln(res, U32.to_nat(nb)) + val : U32), Rd{data, pos, 0, val})
    case False{}:
      +low = U32.and(U32.shrn(val, U32.to_nat((nb - i : U32))), (U32.shln(1, U32.to_nat(i)) - 1 : U32))
      (Rd{data, pos, (nb - i : U32), val}, (U32.shln(res, U32.to_nat(i)) + low : U32))

@unsafe def readn.step(c: Nat, +i: U32, +res: U32, rd: Rd) -> Rd & U32:
  Rd{data, +pos, +nb, +val} = rd
  readn.at(c, U32.is_ge(i, nb), i, res, data, pos, nb, val)

@unsafe def readn.chk(c: Nat, done: Bool, +i: U32, +res: U32, rd: Rd) -> Rd & U32:
  match done:
    case True{}:
      (rd, res)
    case False{}:
      readn.step(c, i, res, fill(3n, rd))

# huff_dec_read_code_n_bits: i bits still to read, res the bits read
@unsafe def readn(c: Nat, +i: U32, +res: U32, rd: Rd) -> Rd & U32:
  match c:
    case 0n:
      (rd, res)
    case 1n+p:
      readn.chk(p, U32.is_zero(i), i, res, rd)

def read(+n: U32, rd: Rd) -> Rd & U32:
  readn(4n, n, 0, rd)

# The codes table (C: t_bin_val codes_table[257]: a presence flag, a length,
# a code of up to 256 bits; here a U32, see README)
type Tab is Type:
  Tab{pres: Array<U32>, len: Array<U32>, code: Array<U32>}

type S is Type:
  S{rd: Rd, tab: Tab}

def S.fin(tab: Tab, r: Rd & U32) -> S & U32:
  (rd, +b) = r
  (S{rd, tab}, b)

def S.read1(s: S) -> S & U32:
  S{rd, tab} = s
  S.fin(tab, read1(rd))

def S.read(+n: U32, s: S) -> S & U32:
  S{rd, tab} = s
  S.fin(tab, read(n, rd))

def S.pres.fin(rd: Rd, ls: Array<U32>, cs: Array<U32>, r: Array<U32> & U32) -> S & U32:
  (ps, +v) = r
  (S{rd, Tab{ps, ls, cs}}, v)

def S.pres(+i: U32, s: S) -> S & U32:
  S{rd, Tab{ps, ls, cs}} = s
  S.pres.fin(rd, ls, cs, Array.get(U32, ps, i))

def S.set_pres(+i: U32, +v: U32, s: S) -> S:
  S{rd, Tab{ps, ls, cs}} = s
  S{rd, Tab{Array.set(U32, ps, i, v), ls, cs}}

def S.set_code(+i: U32, +l: U32, +c: U32, s: S) -> S:
  S{rd, Tab{ps, ls, cs}} = s
  S{rd, Tab{ps, Array.set(U32, ls, i, l), Array.set(U32, cs, i, c)}}

# huff_dec_read_header, first part: which bytes occur
@unsafe def bitmap.at(c: Nat, +i: U32, r: S & U32) -> S:
  (s, +b) = r
  bitmap(c, (i + 1 : U32), S.set_pres(i, b, s))

# a presence bit for each of the bytes 0 .. 255
@unsafe def bitmap(c: Nat, +i: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+p:
      bitmap.at(p, i, S.read1(s))

@unsafe def listed.at(c: Nat, r: S & U32) -> S:
  (s, +b) = r
  listed(c, S.set_pres(b, 1, s))

# or the count less 1 in 5 bits, and each byte in 8
@unsafe def listed(c: Nat, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+p:
      listed.at(p, S.read(8, s))

def first.n(r: S & U32) -> S:
  (s, +n) = r
  listed(U32.to_nat((n + 1 : U32)), s)

def first.pick(z: Bool, s: S) -> S:
  match z:
    case False{}:
      bitmap(256n, 0, s)
    case True{}:
      first.n(S.read(5, s))

def first.at(r: S & U32) -> S:
  (s, +bit) = r
  first.pick(U32.is_zero(bit), s)

# second part: each present symbol's length less 1 (8 bits after a 1, else
# 5) and its code, its last, partial byte first (C: bits[num_byte] down)
@unsafe def bytes.at(c: Nat, +i: U32, +l: U32, +code: U32, r: S & U32) -> S:
  (s, +b) = r
  bytes(c, i, l, (U32.shln(code, 8n) + b : U32), s)

@unsafe def bytes(c: Nat, +i: U32, +l: U32, +code: U32, s: S) -> S:
  match c:
    case 0n:
      S.set_code(i, l, code, s)
    case 1n+p:
      bytes.at(p, i, l, code, S.read(8, s))

def code.part(+i: U32, +l: U32, r: S & U32) -> S:
  (s, +part) = r
  bytes(U32.to_nat(U32.shrn(l, 3n)), i, l, part, s)

def code.at(+i: U32, +l: U32, odd: Bool, s: S) -> S:
  match odd:
    case True{}:
      code.part(i, l, S.read(U32.and(l, 7), s))
    case False{}:
      bytes(U32.to_nat(U32.shrn(l, 3n)), i, l, 0, s)

def code.len(+i: U32, r: S & U32) -> S:
  (s, +lm1) = r
  +l = (lm1 + 1 : U32)
  code.at(i, l, U32.is_ne(U32.and(l, 7), 0), s)

def code.wide(+i: U32, r: S & U32) -> S:
  (s, +bit) = r
  code.len(i, S.read(Bool.pick(U32, U32.is_zero(bit), 5, 8), s))

def code.go(absent: Bool, +i: U32, s: S) -> S:
  match absent:
    case True{}:
      s
    case False{}:
      code.wide(i, S.read1(s))

def code.if(+i: U32, r: S & U32) -> S:
  (s, +p) = r
  code.go(U32.is_zero(p), i, s)

@unsafe def codes(c: Nat, +i: U32, s: S) -> S:
  match c:
    case 0n:
      s
    case 1n+p:
      codes(p, (i + 1 : U32), code.if(i, S.pres(i, s)))

def header(s: S) -> S:
  codes(257n, 0, S.set_pres(256, 1, first.at(S.read1(s))))

# huff_dec_tree_encoding: each code is a path from the root, a 1 to the left
# ---------------------------------------------------------------------------

@unsafe def insert.go(l: Tree, r: Tree, +bit: U32, +code: U32, p: Nat, +byte: U32) -> Tree:
  match bit:
    case 0:
      Node{l, insert(r, code, p, byte)}
    case _:
      Node{insert(l, code, p, byte), r}

@unsafe def insert.node(t: Tree, +bit: U32, +code: U32, p: Nat, +byte: U32) -> Tree:
  match t:
    case Node{l, r}:
      insert.go(l, r, bit, code, p, byte)
    case Empty{}:
      insert.go(Empty{}, Empty{}, bit, code, p, byte)
    case Leaf{b}:
      Leaf{b}

@unsafe def insert(t: Tree, +code: U32, +j: Nat, +byte: U32) -> Tree:
  match j:
    case 0n:
      Leaf{byte}
    case 1n+p:
      insert.node(t, U32.and(U32.shrn(code, p), 1), code, p, byte)

@unsafe def build.ins(c: Nat, +i: U32, +l: U32, ps: Array<U32>, ls: Array<U32>, t: Tree,
                      r: Array<U32> & U32) -> Tab & Tree:
  (cs, +code) = r
  build(c, (i + 1 : U32), Tab{ps, ls, cs}, insert(t, code, U32.to_nat(l), i))

@unsafe def build.if(c: Nat, z: Bool, +i: U32, +l: U32, ps: Array<U32>, ls: Array<U32>,
                     cs: Array<U32>, t: Tree) -> Tab & Tree:
  match z:
    case True{}:
      build(c, (i + 1 : U32), Tab{ps, ls, cs}, t)
    case False{}:
      build.ins(c, i, l, ps, ls, t, Array.get(U32, cs, i))

@unsafe def build.at(c: Nat, +i: U32, ps: Array<U32>, cs: Array<U32>, t: Tree,
                     r: Array<U32> & U32) -> Tab & Tree:
  (ls, +l) = r
  build.if(c, U32.is_zero(l), i, l, ps, ls, cs, t)

# insert the code of each symbol 0 .. 256 that has one
@unsafe def build(c: Nat, +i: U32, tab: Tab, t: Tree) -> Tab & Tree:
  match c:
    case 0n:
      (tab, t)
    case 1n+p:
      Tab{ps, ls, cs} = tab
      build.at(p, i, ps, cs, t, Array.get(U32, ls, i))

# Decoding (C: huff_dec_main's loop)
# ----------------------------------

# the output (C: huff_dec_write_byte into huff_dec_output; here a running
# FNV-1a hash and a count of the bytes)
type W is Data:
  W{h: U32, n: U32}

def put(+b: U32, w: W) -> W:
  W{+h, +n} = w
  W{(U32.xor(h, b) * 16777619 : U32), (n + 1 : U32)}

# a 1 goes left
def pick(+bit: U32, l: Tree, r: Tree) -> Tree:
  match bit:
    case 0:
      r
    case _:
      l

@unsafe def dec.end(+root: Tree, stop: Bool, +b: U32, rd: Rd, w: W) -> Rd & W:
  match stop:
    case True{}:
      (rd, w)
    case False{}:
      dec(root, root, rd, put(b, w))

@unsafe def dec.bit(+root: Tree, l: Tree, r: Tree, w: W, x: Rd & U32) -> Rd & W:
  (rd, +bit) = x
  dec(root, pick(bit, l, r), rd, w)

# walk down from the root by the input's bits to a leaf, write its byte, and
# start again, until the end mark (256)
@unsafe def dec(+root: Tree, t: Tree, rd: Rd, w: W) -> Rd & W:
  match t:
    case Node{l, r}:
      dec.bit(root, l, r, w, read1(rd))
    case Leaf{+b}:
      dec.end(root, U32.is_eq(b, 256), b, rd, w)
    case Empty{}:
      (rd, w)

def run.fin(r: Rd & W) -> Array<U32> & W:
  (rd, w) = r
  Rd{data, _, _, _} = rd
  (data, w)

def run.tree(rd: Rd, w: W, r: Tab & Tree) -> Array<U32> & W:
  (_, +t) = r
  run.fin(dec(t, t, rd, w))

def run.hdr(s: S, w: W) -> Array<U32> & W:
  S{rd, tab} = s
  run.tree(rd, w, build(257n, 0, tab, Empty{}))

# huff_dec_main on the encoded bytes, from a fresh reader
def run(data: Array<U32>, w: W) -> Array<U32> & W:
  run.hdr(header(S{Rd{data, 0, 0, 0}, Tab{Array.new(U32, 9n, 0), Array.new(U32, 9n, 0), Array.new(U32, 9n, 0)}}), w)

@unsafe def runs.at(c: Nat, r: Array<U32> & W) -> W:
  (data, w) = r
  runs(c, data, w)

@unsafe def runs(c: Nat, data: Array<U32>, w: W) -> W:
  match c:
    case 0n:
      w
    case 1n+p:
      runs.at(p, run(data, w))

# TACLeBench's huff_dec_encoded: the 600-character text, encoded
def encoded() -> List<U32>:
  [
    128, 0, 0, 0, 80, 133, 32, 32, 128, 100, 4, 32, 63, 239, 255, 240,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    4, 7, 167, 21, 129, 232, 69, 120, 132, 217, 20, 162, 19, 164, 39, 133,
    252, 138, 105, 20, 194, 19, 129, 240, 172, 138, 248, 150, 11, 11, 240, 201,
    68, 64, 114, 53, 17, 42, 37, 195, 128, 212, 116, 194, 41, 98, 52, 51,
    12, 132, 112, 244, 3, 36, 33, 52, 39, 135, 164, 33, 62, 156, 87, 14,
    110, 22, 87, 50, 85, 198, 99, 142, 140, 194, 81, 78, 158, 84, 129, 254,
    129, 248, 110, 179, 159, 192, 145, 133, 184, 184, 28, 210, 96, 146, 73, 10,
    226, 21, 83, 152, 74, 13, 111, 132, 199, 202, 219, 241, 74, 193, 167, 105,
    222, 31, 147, 6, 55, 31, 129, 40, 232, 52, 153, 160, 148, 18, 36, 197,
    45, 216, 202, 86, 30, 31, 177, 90, 133, 138, 248, 23, 81, 195, 160, 100,
    215, 93, 50, 185, 225, 251, 23, 6, 230, 225, 229, 112, 71, 80, 96, 141,
    205, 176, 230, 85, 196, 9, 24, 93, 90, 121, 225, 76, 68, 152, 63, 25,
    107, 140, 101, 204, 214, 77, 26, 194, 96, 18, 48, 77, 210, 137, 1, 253,
    4, 230, 248, 56, 240, 224, 111, 163, 95, 10, 12, 223, 7, 234, 167, 129,
    40, 36, 96, 135, 125, 245, 250, 2, 198, 120, 127, 0, 145, 133, 213, 167,
    135, 149, 195, 67, 235, 108, 9, 24, 87, 17, 102, 152, 37, 4, 222, 131,
    188, 144, 73, 36, 128, 73, 20, 81, 152, 177, 133, 248, 28, 165, 131, 120,
    127, 240, 242, 184, 104, 125, 109, 129, 35, 30, 4, 145, 65, 202, 88, 9,
    138, 103, 44, 205, 100, 167, 24, 152, 11, 24, 51, 37, 66, 9, 24, 31,
    174, 202, 212, 49, 152, 18, 96, 155, 208, 119, 146, 45, 97, 48, 56, 28,
    194, 90, 224, 204, 144, 232, 176, 36, 96, 126, 187, 43, 83, 12, 121, 129,
    209, 96, 197, 35, 2, 54, 176, 249, 92, 208, 204, 145, 188, 41, 170, 180,
    71, 16, 36, 96, 126, 187, 43, 83, 19, 0, 145, 129, 100, 209, 15, 43,
    135, 55, 6, 238, 180, 194, 90, 17, 229, 115, 21, 168, 251, 140, 131, 162,
    217, 166, 93, 22, 4, 140, 31, 91, 166, 55, 25, 202, 192, 111, 20, 171,
    207, 39, 192
  ]

def load(xs: List<U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case []:
      a
    case x <> t:
      load(t, (i + 1 : U32), Array.set(U32, a, i, x))

def report(+r: U32, w: W) -> String:
  W{+h, +n} = w
  "runs " ++ U32.show(r) ++ "\nbytes " ++ U32.show(n) ++ "\nhash " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +r : Nat = Nat.mul(48000n, List.length(&1, String, args))
    IO.print(report(U32.from_nat(r), runs(r, load(encoded(), 0, Array.new(U32, 9n, 0)), W{2166136261, 0})))
