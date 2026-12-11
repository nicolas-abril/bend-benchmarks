#!/bin/sh
# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# Licence: MIT (LICENSES/this-repo-MIT).
# Makes the input file the kostya programs read, in DIR: tools/run.py calls it
# with its inputs directory before running a program whose args.txt names
# $INPUTS. A file already there is kept (it is written under a temporary
# name, then renamed, so a stopped run leaves none half-written).
#   DIR/1.json   json/generate.py 262144 (57.6 MB; the reference reads
#                /tmp/1.json, generate_json.rb's 524,288 coordinates)
# usage: inputs.sh DIR
set -eu
dir=$1
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$dir"
if [ ! -s "$dir/1.json" ]; then
  ${PYTHON:-python3} "$here/json/generate.py" 262144 "$dir/1.json.tmp"
  mv "$dir/1.json.tmp" "$dir/1.json"
fi
