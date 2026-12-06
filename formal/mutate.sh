#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Mutation testing for the formal checks. Each line of the mutants file is
#   name<TAB>file<TAB>old text<TAB>new text
# (\t in old/new for a tab). The unmutated tree must pass first. Each mutant is applied (old must match exactly once),
# run_fec.sh and the decoder contracts run, and the file is restored from git. A mutant is KILLED when either fails.
# usage: formal/mutate.sh formal/mutants/<item>.tsv      exit 0 only if the baseline passes and every mutant is killed
set -uo pipefail
cd "$(dirname "$0")/.."
OUT=${OUT:-build/formal}
check() {
	formal/run_fec.sh > "$OUT/mut_vec.log" 2>&1 || return 1
	cc -std=c11 -O2 -Icore -Ihal -Iinclude -I. -o "$OUT/fec_decoders" formal/harness/fec_decoders.c \
		core/dmr/fec/dmrFec.c core/dmr/fec/dmrCach.c core/dmr/call/dmr_lc.c ${EXTRA_SRC:-} > "$OUT/mut_cc.log" 2>&1 || return 1
	"$OUT/fec_decoders" > "$OUT/mut_dec.log" 2>&1
}
mkdir -p "$OUT"
[ -z "$(git status --porcelain core)" ] || { echo "core/ has local changes: refusing to mutate"; exit 2; }
check || { echo "BASELINE FAILS: fix the checks first"; tail -5 "$OUT/mut_vec.log"; exit 2; }
echo "baseline passes"
survivors=0
while IFS=$'\t' read -r name file old new; do
	[ -z "$name" ] || [ "${name:0:1}" = "#" ] && continue
	old=${old//\\t/$'\t'}; new=${new//\\t/$'\t'}
	n=$(python3 -c 'import sys; print(open(sys.argv[1]).read().count(sys.argv[2]))' "$file" "$old")
	if [ "$n" != 1 ]; then echo "NOT APPLIED  $name ($n matches in $file)"; survivors=$((survivors + 1)); continue; fi
	python3 -c 'import sys; p,o,n=sys.argv[1:]; s=open(p).read(); open(p,"w").write(s.replace(o,n,1))' "$file" "$old" "$new"
	if check; then echo "SURVIVED     $name"; survivors=$((survivors + 1)); else echo "KILLED       $name"; fi
	git checkout -q -- "$file"
done < "$1"
[ -z "$(git status --porcelain core)" ] || { echo "core/ not restored!"; exit 3; }
echo "survivors: $survivors"
[ "$survivors" = 0 ]
