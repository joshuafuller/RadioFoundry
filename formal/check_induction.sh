#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
set -euo pipefail
cd "$(dirname "$0")"

target=${1:-}
mutant_length=1
case "$target" in
	SyncWindow) model=WakeInduction setup=TimerSetup stem=Timer ;;
	WakeBudget) model=WakeInduction setup=BudgetSetup stem=Budget ;;
	TermFollowsBurstF) model=CallTxInduction setup=CallSetup stem=Boundary; mutant_length=2 ;;
	TermOnDrain) model=CallTxInduction setup=CallSetup stem=Count; mutant_length=2 ;;
	AckAnswersRequest) model=SuppSvcInduction setup=SignalSetup stem=Signal ;;
	CreditMatchesRequest) model=CnfCreditInduction setup=CreditSetup stem=Credit; mutant_length=2 ;;
	*) echo "unknown induction target: $target" >&2; exit 2 ;;
esac

apalache=${APALACHE:-$HOME/.local/share/apalache-0.63.0/bin/apalache-mc}
out="$PWD/../build/formal/induction/$target"
mkdir -p "$out"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export TMPDIR=${TMPDIR:-/tmp}

check() {
	local pass=$1 init=$2 inv=$3 length=$4
	"$apalache" --out-dir="$out/$pass" check --no-deadlock --cinit="$setup" \
		--init="$init" --inv="$inv" --length="$length" "$model.tla" > "$out/$pass.log" 2>&1
}

mutant="$PWD/mutants/$target.patch"
cd tla
check base Init "${stem}Invariant" 0 || { cat "$out/base.log"; exit 1; }
check step "${stem}IndInv" "${stem}Invariant" 1 || { cat "$out/step.log"; exit 1; }
cp -- ./*.tla "$scratch"
cd "$scratch"
patch --quiet --batch --fuzz=0 -p0 < "$mutant"
status=0
check mutant "${stem}IndInv" "$target" "$mutant_length" || status=$?
if [[ $status != 12 ]] || ! rg -q 'State [1-9][0-9]*: state invariant [0-9]+ violated' "$out/mutant.log"; then
	cat "$out/mutant.log"
	echo "$target: expected a successor-state invariant violation" >&2
	exit 1
fi
echo "$target: base and step pass; mutant violates $target (logs in $out)"
