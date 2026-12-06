#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Mutation testing for the formal checks. Each line of the mutants file is
#   name<TAB>file<TAB>old text<TAB>new text
# (\t in old/new for a tab). The unmutated tree must pass first. Mutants run in a disposable copy of core/.
# A mutant is KILLED when run_fec.sh or the decoder contracts fail.
# usage: formal/mutate.sh formal/mutants/<item>.tsv      exit 0 only if the baseline passes and every mutant is killed
set -uo pipefail
cd "$(dirname "$0")/.."
OUT=${OUT:-build/formal}
tree=$PWD
mutants=$(realpath "$1") || exit 2
check() {
	formal/run_fec.sh > "$OUT/mut_vec.log" 2>&1 || return 1
	cc -std=c11 -O2 -Icore -Ihal -Iinclude -I. -o "$OUT/fec_decoders" formal/harness/fec_decoders.c \
		core/dmr/fec/dmrFec.c core/dmr/fec/dmrCach.c core/dmr/call/dmr_lc.c ${EXTRA_SRC:-} > "$OUT/mut_cc.log" 2>&1 || return 1
	"$OUT/fec_decoders" > "$OUT/mut_dec.log" 2>&1
}
mkdir -p "$OUT"
OUT=$(realpath "$OUT") || exit 2
export OUT
scratch=$(mktemp -d "$OUT/mutants.XXXXXX") || exit 2
trap 'rm -rf -- "$scratch"' EXIT
cp -R core "$scratch" || exit 2
for dir in formal hal include drivers; do ln -s "$tree/$dir" "$scratch/$dir" || exit 2; done
cd "$scratch" || exit 2
check || { echo "BASELINE FAILS: fix the checks first"; tail -5 "$OUT/mut_vec.log"; exit 2; }
echo "baseline passes"
survivors=0
while IFS=$'\t' read -r name file old new; do
	[ -z "$name" ] || [ "${name:0:1}" = "#" ] && continue
	case "$file" in core/*) ;; *) echo "mutation outside copied core/: $file"; exit 2;; esac
	old=${old//\\t/$'\t'}; new=${new//\\t/$'\t'}
	n=$(python3 -c 'import sys; print(open(sys.argv[1]).read().count(sys.argv[2]))' "$file" "$old")
	if [ "$n" != 1 ]; then echo "NOT APPLIED  $name ($n matches in $file)"; survivors=$((survivors + 1)); continue; fi
	python3 -c 'import sys; p,o,n=sys.argv[1:]; s=open(p).read(); open(p,"w").write(s.replace(o,n,1))' "$file" "$old" "$new"
	if check; then echo "SURVIVED     $name"; survivors=$((survivors + 1)); else echo "KILLED       $name"; fi
	cp -- "$tree/$file" "$file" || exit 2
done < "$mutants"
echo "survivors: $survivors"
[ "$survivors" = 0 ]
