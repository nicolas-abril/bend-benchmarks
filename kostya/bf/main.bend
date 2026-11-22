# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of kostya/benchmarks @ 5bc68b3705, brainfuck/bf.hs (the Haskell
# interpreter: a zipper tape and an op tree), run on brainfuck/bench.b, which is
# embedded below; deviations in kostya/README.md.
# Licence: MIT (LICENSES/kostya-benchmarks-MIT, for the program it ports and bench.b).
#
# A Brainfuck interpreter: parse the program text into a tree of ops (a loop
# holds its body), then run it on a tape that is a zipper (the cells left of
# the head, the head, the cells right of it), one op at a time with no
# merging of runs. Output goes to a printer that either collects the text or,
# quiet, folds it into a two-sum checksum. Before the run, the interpreter
# checks itself on a Hello World program, as the reference does. The program
# runs length(IO.args) times (once with no arguments) and prints bench.b's
# output.

import Base

type Op is Data:
  OInc{d: U32}
  OLeft{}
  ORight{}
  OPrint{}
  OLoop{body: List<&2, Op>}

# a cell is an Int in the reference; here a U32 that wraps (bench.b's cells
# stay in 0..255, and only the test against 0 and the printed value matter)
type Tape is Type:
  Tape{l: List<U32>, c: U32, r: List<U32>}

# the printer: the two sums of quiet mode, and the text printed otherwise
# (consed in reverse; written out at the end)
type Printer is Data:
  Printer{sum1: U32, sum2: U32, quiet: Bool, out: String}

# Parsing
# -------

# what one character of the program is
type Tok is Data:
  TOp{op: Op}
  TOpen{}
  TClose{}
  TSkip{}

def tok(c: Char) -> Tok:
  +k = Char.to_u32(c)
  Bool.pick(Tok, U32.is_eq(k, 43), TOp{OInc{1}},
  Bool.pick(Tok, U32.is_eq(k, 45), TOp{OInc{4294967295}},
  Bool.pick(Tok, U32.is_eq(k, 62), TOp{ORight{}},
  Bool.pick(Tok, U32.is_eq(k, 60), TOp{OLeft{}},
  Bool.pick(Tok, U32.is_eq(k, 46), TOp{OPrint{}},
  Bool.pick(Tok, U32.is_eq(k, 91), TOpen{},
  Bool.pick(Tok, U32.is_eq(k, 93), TClose{}, TSkip{})))))))

# the parser's state: the ops of the innermost open loop so far (reversed),
# and the ops of every enclosing level (each reversed)
type PState is Data:
  PState{acc: List<&2, Op>, outer: List<&2, List<&2, Op>>}

def step(t: Tok, s: PState) -> PState:
  match t s:
    case TOp{op} PState{acc, outer}:
      PState{op <> acc, outer}
    case TOpen{} PState{acc, outer}:
      PState{[], acc <> outer}
    case TClose{} PState{acc, top <> outer}:
      PState{OLoop{List.reverse(&2, Op, acc)} <> top, outer}
    case TClose{} PState{acc, []}:
      PState{acc, []}
    case TSkip{} s:
      s

def finish(s: PState) -> List<&2, Op>:
  match s:
    case PState{acc, outer}:
      List.reverse(&2, Op, acc)

def parse(cs: String, s: PState) -> List<&2, Op>:
  match cs:
    case SNil{}:
      finish(s)
    case SCon{c, t}:
      parse(t, step(tok(c), s))

# Running
# -------

def write(p: Printer, +n: U32) -> Printer:
  match p:
    case Printer{s1, s2, True{}, out}:
      +n1 = U32.mod(U32.add(s1, n), 255)
      Printer{n1, U32.mod(U32.add(n1, s2), 255), True{}, out}
    case Printer{s1, s2, False{}, out}:
      Printer{s1, s2, False{}, SCon{Chr{n}, out}}

def checksum(p: Printer) -> U32:
  match p:
    case Printer{s1, s2, q, out}:
      U32.or(U32.shln(s2, 8n), s1)

def move_left(t: Tape) -> Tape:
  match t:
    case Tape{[], n, rs}:
      Tape{[], 0, n <> rs}
    case Tape{x <> ls, n, rs}:
      Tape{ls, x, n <> rs}

def move_right(t: Tape) -> Tape:
  match t:
    case Tape{ls, n, []}:
      Tape{n <> ls, 0, []}
    case Tape{ls, n, x <> rs}:
      Tape{n <> ls, x, rs}

# run: one op at a time; a loop runs its body while the head is not zero, then
# the ops after it (the reference's `run (op:ops)` after the body)
@unsafe def run(+ops: List<&2, Op>, t: Tape, p: Printer) -> Tape & Printer:
  match ops t:
    case [] t:
      (t, p)
    case OInc{+d} <> rest Tape{l, c, r}:
      run(rest, Tape{l, U32.add(c, d), r}, p)
    case OLeft{} <> rest t:
      run(rest, move_left(t), p)
    case ORight{} <> rest t:
      run(rest, move_right(t), p)
    case OPrint{} <> rest Tape{l, +c, r}:
      run(rest, Tape{l, c, r}, write(p, c))
    case OLoop{+body} <> rest Tape{l, +c, r}:
      run.loop(body, rest, Tape{l, c, r}, p, U32.is_zero(c))

@unsafe def run.loop(+body: List<&2, Op>, +rest: List<&2, Op>, t: Tape, p: Printer, z: Bool) -> Tape & Printer:
  match z:
    case True{}:
      run(rest, t, p)
    case False{}:
      run.again(body, rest, run(body, t, p))

@unsafe def run.again(+body: List<&2, Op>, +rest: List<&2, Op>, r: Tape & Printer) -> Tape & Printer:
  match r:
    case (Tape{l, +c, rr}, p):
      run.loop(body, rest, Tape{l, c, rr}, p, U32.is_zero(c))

def run.printer(r: Tape & Printer) -> Printer:
  (t, p) = r
  p

def interpret(src: String, p: Printer) -> Printer:
  run.printer(run(parse(src, PState{[], []}), Tape{[], 0, []}, p))

# verify: the checksum of a Hello World program's output equals the checksum
# of "Hello World!\n" written directly
def fold_write(s: String, p: Printer) -> Printer:
  match s:
    case SNil{}:
      p
    case SCon{c, t}:
      fold_write(t, write(p, Char.to_u32(c)))

def verify() -> Bool:
  src = {"++++++++[>++++[>++>+++>+++>+<<<<-]>+>+>->>+[<]<-]>>.>---.+++++++..+++.>>.<-.<.+++.------.--------.>>+.>++." : String}
  left = checksum(interpret(src, Printer{0, 0, True{}, ""}))
  right = checksum(fold_write("Hello World!\n", Printer{0, 0, True{}, ""}))
  U32.is_eq(left, right)

def bench_b() -> String:
  " Benchmark brainf*ck program\n>++[<+++++++++++++>-]<[[>+>+<<-]>[<+>-]++++++++\n[>++++++++<-]>.[-]<<>++++++++++[>++++++++++[>++\n++++++++[>++++++++++[>++++++++++[>++++++++++[>+\n+++++++++[-]<-]<-]<-]<-]<-]<-]<-]++++++++++.\n  "

def output(p: Printer) -> String:
  match p:
    case Printer{s1, s2, q, out}:
      String.reverse(out)

# the benchmark, n times; the text printed by the last run
def repeat(n: Nat, last: String) -> String:
  match n:
    case 0n:
      last
    case 1n+k:
      repeat(k, output(interpret(bench_b(), Printer{0, 0, False{}, ""})))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    ok : Bool = verify()
    IO.write(Bool.pick(String, ok, "", "verify failed\n") ++ repeat(List.length(&1, String, args), ""))
