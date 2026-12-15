#!/usr/bin/env python3
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# usage: boyer_gen.py boyer.ml > data.bend
# Reads operf-micro's boyer.ml and prints the data part of operf-micro/boyer/main.bend:
# the head ids, the lemma table (per head, in the order of its props field:
# the last lemma added first), the substitution and the term.
import re, sys

src = open(sys.argv[1]).read()
lem_src = src[src.index("let _ =\n"):src.index("(* Tautology checker *)")]
subst_src = src[src.index("let subst ="):src.index("let term =")]
term_src = src[src.index("let term ="):src.index("open Micro_bench_types")]

def tokens(s):
    return re.findall(r'CProp|CVar|Bind|"[^"]*"|\d+|[()\[\];,]', s)

class P:
    def __init__(self, toks): self.t = toks; self.i = 0
    def peek(self): return self.t[self.i]
    def take(self, x=None):
        tok = self.t[self.i]; self.i += 1
        if x is not None: assert tok == x, (tok, x, self.t[self.i-5:self.i+5])
        return tok
    def cterm(self):
        k = self.take()
        if k == "CVar":
            return ("var", int(self.take()))
        assert k == "CProp", k
        self.take("("); name = self.take()[1:-1]; self.take(","); self.take("[")
        args = []
        while self.peek() != "]":
            args.append(self.cterm())
            if self.peek() == ";": self.take(";")
        self.take("]"); self.take(")")
        return ("prop", name, args)

heads = {}
def hid(name):
    if name not in heads: heads[name] = len(heads)
    return heads[name]
for n in ["true", "false", "if"]: hid(n)

# lemmas: add (CProp ...) ; ...
toks = tokens(lem_src)
p = P(toks)
lemmas = []
while p.i < len(toks):
    while p.i < len(toks) and p.peek() != "CProp":
        p.take()
    if p.i >= len(toks): break
    t = p.cterm()
    lemmas.append(t)

def walk(t):
    if t[0] == "prop":
        hid(t[1])
        for a in t[2]: walk(a)
for t in lemmas: walk(t)

props = {}
for t in lemmas:  # add_lemma: Prop(_, [Prop(headl,_) as left; right])
    assert t[0] == "prop" and len(t[2]) == 2 and t[2][0][0] == "prop"
    left, right = t[2]
    props.setdefault(left[1], []).insert(0, (left, right))

st = tokens(subst_src); p = P(st); binds = []
while p.i < len(st):
    if p.peek() == "Bind":
        p.take(); p.take("("); v = int(p.take()); p.take(",")
        while p.peek() != "CProp": p.take()
        b = p.cterm(); walk(b); binds.append((v, b))
    else:
        p.take()
tt = tokens(term_src); p = P(tt)
while p.peek() != "CProp": p.take()
term = p.cterm(); walk(term)

def bend(t):
    if t[0] == "var":
        return f"TVar{{{t[1]}}}"
    args = ", ".join(bend(a) for a in t[2])
    return f"TProp{{{heads[t[1]]}, [{args}]}}"

out = []
out.append(f"# {len(heads)} heads, {len(lemmas)} lemmas; head ids:")
names = sorted(heads, key=lambda n: heads[n])
line = "#"
for n in names:
    item = f" {heads[n]}={n}"
    if len(line) + len(item) > 100:
        out.append(line); line = "#"
    line += item
out.append(line)
out.append("")
depth = max(1, (len(heads) - 1).bit_length())
for n in names:
    if n not in props: continue
    out.append(f"# {n}: {len(props[n])} lemma(s), last added first")
    out.append(f"def lemmas.h{heads[n]}() -> List<&2, Lemma>:")
    items = [f"Lemma{{{bend(l)},\n      {bend(r)}}}" for (l, r) in props[n]]
    out.append("  [" + ",\n    ".join(items) + "]")
    out.append("")
out.append(f"def lemma_table() -> Array<List<&2, Lemma>>:")
out.append(f"  t = Array.new(List<&2, Lemma>, {depth}n, [])")
for n in names:
    if n in props:
        out.append(f"  t = Array.set(List<&2, Lemma>, t, {heads[n]}, lemmas.h{heads[n]}())")
out.append("  t")
out.append("")
out.append("def subst() -> List<&2, Bind>:")
out.append("  [" + ",\n    ".join(f"Bind{{{v}, {bend(b)}}}" for v, b in binds) + "]")
out.append("")
out.append("def term() -> Term:")
out.append("  " + bend(term))
print("\n".join(out))
print(f"heads {len(heads)} lemmas {len(lemmas)} heads-with-props {len(props)}", file=sys.stderr)
