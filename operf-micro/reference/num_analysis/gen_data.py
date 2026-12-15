#!/usr/bin/env python3
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Writes the Bend defs that hold a num_analysis data set, read from the OCaml
# file that holds it: its float (F32) or integer (U32) literals as lists of at
# most 500 literals each (a longer literal list overflows the Bend compiler's
# stack) and a def NAME(a) that stores them in an Array from slot 0 on, in
# order. Negative literals become F32.neg(..) (Bend has no negative literal).
#   gen_data.py PROGRAM DATA.ml   (PROGRAM: levinson_durbin with
#   levinson_durbin_ds.ml, k_means with k_means_ds.ml, lu_decomposition with
#   lu_decomposition.ml, naive_multilayer with naive_multilayer_ds.ml)
import re, sys

NUM = r'-?(?:\d+\.\d*(?:e-?\d+)?|\d+e-?\d+|\d+)'

def literal(v):
    neg = v.startswith('-')
    v = v.lstrip('-')
    if 'e' in v and '.' not in v.split('e')[0]:
        m, e = v.split('e'); v = m + '.0e' + e
    elif v.endswith('.'):
        v += '0'
    elif '.' not in v and 'e' not in v:
        v += '.0'
    return f'F32.neg({v})' if neg else v

def values(text):
    return re.findall(NUM, text)

def defs(name, vals, chunk=500, ty='F32'):
    out = []
    parts = [vals[i:i + chunk] for i in range(0, len(vals), chunk)]
    for k, part in enumerate(parts):
        lits = [literal(v) if ty == 'F32' else v for v in part]
        rows = ',\n  '.join(', '.join(lits[i:i + 6]) for i in range(0, len(lits), 6))
        out.append(f'def {name}.c{k}() -> List<&2, {ty}>:\n  [{rows}]\n')
    call = 'a'
    for k in range(len(parts)):
        call = f'{"load" if ty == "F32" else "load.u32"}({name}.c{k}(), {k * chunk}, {call})'
    out.append(f'# {len(vals)} values\ndef {name}(a: Array<{ty}>) -> Array<{ty}>:\n  {call}\n')
    return '\n'.join(out)

LOAD = '''# a.(i + k) <- the k-th value of xs
def load(xs: List<&2, F32>, +i: U32, a: Array<F32>) -> Array<F32>:
  match xs:
    case Nil{}:
      a
    case Con{h, t}:
      load(t, (i + 1 : U32), Array.set(F32, a, i, h))
'''

LOAD_U32 = '''# a.(i + k) <- the k-th value of xs
def load.u32(xs: List<&2, U32>, +i: U32, a: Array<U32>) -> Array<U32>:
  match xs:
    case Nil{}:
      a
    case Con{h, t}:
      load.u32(t, (i + 1 : U32), Array.set(U32, a, i, h))
'''

def section(prog, src):
    """The data section of operf-micro/num_analysis/<prog>/main.bend, from
    the OCaml file holding the data (src: its text)."""
    if prog == 'levinson_durbin':
        out = LOAD + '\n'
        for nm in 'aiueo':
            i = src.index(f'let {nm} = [|'); j = src.index('|]', i)
            out += defs('snd_' + nm, values(src[i + len(f'let {nm} = [|'):j])) + '\n'
        return out
    if prog == 'k_means':
        pairs = re.findall(r'\(\[\|\s*(' + NUM + r')\s*;\s*(' + NUM + r')\s*\|\]\s*,\s*(\d+)\s*\)', src)
        return (LOAD + '\n' + LOAD_U32 + '\n# the samples, x and y of each\n'
                + defs('samples', [v for p in pairs for v in p[:2]]) + '\n# the true classes\n'
                + defs('answers', [p[2] for p in pairs], ty='U32') + '\n')
    if prog in ('lu_decomposition', 'qr_decomposition'):
        i = src.index('let a ='); j = src.index('let main')
        rows = re.findall(r'\[\|([^\[\]|]*)\|\]', src[i:j])
        return LOAD + '\n' + defs('matrix', [v for r in rows for v in values(r)]) + '\n'
    if prog == 'naive_multilayer':
        ss = re.findall(r'\(\[\|([^|]*)\|\],\s*(class_\w+)\)', src)
        ts = []
        for _, c in ss:
            ts += ['1.0', '0.0'] if c == 'class_good' else ['0.0', '1.0']
        return (LOAD + '\n# the samples, 34 values each\n' + defs('samples', [v for x, _ in ss for v in values(x)])
                + '\n# the targets: class_good [|1; 0|], class_bad [|0; 1|]\n' + defs('targets', ts) + '\n')
    raise SystemExit('unknown program ' + prog)

if __name__ == '__main__':
    # gen_data.py PROGRAM DATA.ml: prints PROGRAM's data section (the defs
    # between its "The data set" / "The matrix" heading and its main)
    print(section(sys.argv[1], open(sys.argv[2]).read()), end='')
