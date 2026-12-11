#!/bin/sh
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Makes the input files the clbg programs read, in DIR: fasta's output, as
# the Benchmarks Game pipes it into reverse-complement and regex-redux,
# written by the C fasta reference (fasta/reference/fasta.c). tools/run.py
# calls it with its inputs directory before running a program whose
# args.txt names $INPUTS. A file already there is kept (each is written
# under a temporary name, then renamed, so a stopped run leaves none
# half-written).
#   DIR/fasta-25000000.txt   fasta 25000000 (254 MB; reverse-complement)
#   DIR/fasta-1000000.txt    fasta 1000000 (10 MB; regex-redux)
# usage: inputs.sh DIR
set -eu
dir=$1
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$dir"
gen="$dir/fasta"
if [ ! -x "$gen" ] || [ "$here/fasta/reference/fasta.c" -nt "$gen" ]; then
  ${CC:-cc} -O2 -w "$here/fasta/reference/fasta.c" -o "$gen.tmp"
  mv "$gen.tmp" "$gen"
fi
for n in 25000000 1000000; do
  f="$dir/fasta-$n.txt"
  if [ ! -s "$f" ]; then
    "$gen" "$n" > "$f.tmp"
    mv "$f.tmp" "$f"
  fi
done
