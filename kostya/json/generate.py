#!/usr/bin/env python3
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Writes the document kostya/json/main.bend generates for N coordinates (the
# shape of kostya/benchmarks' json/generate_json.rb, with a deterministic
# hash in place of Ruby's unseeded rand), so that a reference can parse the
# very same text.
# usage: generate.py N OUT
import sys

def mix(x):  # lowbias32
    x &= 0xffffffff
    x ^= x >> 16; x = (x * 0x7feb352d) & 0xffffffff
    x ^= x >> 15; x = (x * 0x846ca68b) & 0xffffffff
    x ^= x >> 16
    return x

def draw(i, j):
    return mix((i * 64 + j) & 0xffffffff)

def digits(i, j, n):
    return "".join(chr(48 + draw(i, j + k) % 10) for k in range(n))

def coord(i):
    x = "-%d.%se-30" % (1 + draw(i, 0) % 9, digits(i, 1, 15))
    y = "%d.%se+30" % (1 + draw(i, 16) % 9, digits(i, 17, 16))
    z = "0.%s" % digits(i, 33, 16)
    name = "".join(chr(97 + draw(i, 49 + k) % 26) for k in range(6)) + " %d" % (draw(i, 55) % 10000)
    return ('    {\n'
            '      "x": %s,\n'
            '      "y": %s,\n'
            '      "z": %s,\n'
            '      "name": "%s",\n'
            '      "opts": {\n'
            '        "1": [\n'
            '          1,\n'
            '          true\n'
            '        ]\n'
            '      }\n'
            '    }') % (x, y, z, name)

n = int(sys.argv[1])
doc = '{\n  "coordinates": [\n' + ",\n".join(coord(i) for i in range(n)) + '\n  ],\n  "info": "some info"\n}'
open(sys.argv[2], "w").write(doc)
