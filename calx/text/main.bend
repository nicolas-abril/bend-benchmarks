# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/text/text.c (the
# workload of text.calx and text.py); deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# text: building and taking apart text. n CSV-like lines
# "i,user<i % 1000>,<i * 7 % 10007>.<i % 100, two digits>,<word i % 5>\n"
# are built onto one string; each line is split at its commas, and the fourth
# field upper-cased, the second and the third joined with " | " onto a second
# string; the lines whose second field is "user42" are counted; and every
# "user" in the second string is replaced by "u". Prints the lengths of the
# three strings and the count. n = 400,000 times the number of command-line
# words (calx runs n = 1,000,000). Strings are Base's String, a list of
# characters, built with ++ and taken apart with String.lines, String.split
# and String.to_upper, as text.calx and text.py use their language's strings.

import Base

def word(+k: Nat) -> String:
  match k:
    case 0n:
      "alpha"
    case 1n:
      "beta"
    case 2n:
      "gamma"
    case 3n:
      "delta"
    case 4n+_:
      "epsilon"

# %02lld
def two(+x: Nat) -> String:
  Bool.pick(String, (x < 10n : Nat), "0", "") ++ Nat.show(x)

def line(+i: Nat) -> String:
  Nat.show(i) ++ ",user" ++ Nat.show((i % 1000n : Nat)) ++ ","
    ++ Nat.show((i * 7n % 10007n : Nat)) ++ "." ++ two((i % 100n : Nat)) ++ ","
    ++ word((i % 5n : Nat)) ++ "\n"

# lines i .. i + k - 1
def build(k: Nat, +i: Nat) -> String:
  match k:
    case 0n:
      ""
    case 1n+p:
      line(i) ++ build(p, 1n+i)

# One line's fields: its piece of the second string goes in front of the
# rest's, and a match adds one to the count. The empty string after the last
# "\n" has one field and adds nothing.
def piece(fields: List<&2, String>, rest: String & Nat) -> String & Nat:
  match fields:
    case [f0, +f1, f2, f3]:
      (out, +m) = rest
      (String.to_upper(f3) ++ " | " ++ f1 ++ " | " ++ f2 ++ "\n" ++ out,
        (m + Bool.pick(Nat, String.eq(f1, "user42"), 1n, 0n) : Nat))
    case _:
      rest

def pieces(ls: List<&2, String>) -> String & Nat:
  match ls:
    case Nil{}:
      ("", 0n)
    case Con{l, t}:
      piece(String.split(l, ','), pieces(t))

# s with every "user" replaced by "u"; hit: s starts with "user"
def replace(s: String, hit: Bool) -> String:
  match s hit:
    case SCon{u, SCon{_, SCon{_, SCon{_, +t}}}} True{}:
      SCon{u, replace(t, String.starts_with(t, "user"))}
    case SCon{c, +t} _:
      SCon{c, replace(t, String.starts_with(t, "user"))}
    case SNil{} _:
      ""

def report(+built: Nat, r: String & Nat) -> String:
  (+out, +m) = r
  "built " ++ Nat.show(built) ++ "\nout " ++ Nat.show(String.length(out))
    ++ "\nmatches " ++ Nat.show(m) ++ "\nreplaced "
    ++ Nat.show(String.length(replace(out, String.starts_with(out, "user"))))
    ++ "\n"

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = (400000n * List.length(&1, String, args) : Nat)
    +built : String = build(n, 0n)
    IO.write(report(String.length(built), pieces(String.lines(built))))
