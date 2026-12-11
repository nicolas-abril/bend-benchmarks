#!/bin/sh
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Makes the input files the calx programs read, at calx's sizes (the sizes
# expected.txt was made at), in DIR: tools/run.py calls it with its inputs
# directory before running a program whose args.txt names $INPUTS. A file
# already there is kept (each is written under a temporary name, then
# renamed, so a stopped run leaves none half-written).
#   DIR/sales.csv            inputs csv 1000000
#   DIR/access.log           inputs log 1000000
#   DIR/words.txt            inputs words 5000000
#   DIR/numbers/ints.bin, floats.bin, strings.txt
#                            inputs numbers 5000000 1000000
# About 250 MB in all.
# usage: inputs.sh DIR
set -eu
dir=$1
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$dir/numbers"
gen="$dir/inputs"
if [ ! -x "$gen" ] || [ "$here/inputs.c" -nt "$gen" ]; then
  ${CC:-cc} -O2 "$here/inputs.c" -o "$gen.tmp"
  mv "$gen.tmp" "$gen"
fi
put() { # put FILE ARGS...: FILE from inputs ARGS... unless it is there
  f=$1; shift
  if [ ! -s "$dir/$f" ]; then
    "$gen" "$@" > "$dir/$f.tmp"
    mv "$dir/$f.tmp" "$dir/$f"
  fi
}
put sales.csv csv 1000000
put access.log log 1000000
put words.txt words 5000000
if [ ! -s "$dir/numbers/strings.txt" ]; then
  rm -rf "$dir/numbers.tmp"
  mkdir -p "$dir/numbers.tmp"
  "$gen" numbers 5000000 1000000 "$dir/numbers.tmp"
  rm -rf "$dir/numbers"
  mv "$dir/numbers.tmp" "$dir/numbers"
fi
