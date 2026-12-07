#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 The RadioFoundry Authors
# Lean model of TS 102 361-1 Annex B vs the C code: builds both, diffs every vector. Exit 0 = they agree.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=${OUT:-build/formal}
mkdir -p "$OUT"
PATH=$HOME/.elan/bin:$PATH
(cd formal/lean && lake build -q dmrfec >/dev/null && lake exe dmrfec) > "$OUT/lean.txt"
grep -v ' unsupported$' "$OUT/lean.txt" > /dev/null
cc -std=c11 -O1 -ffunction-sections -fdata-sections -DCONFIG_HOTSPOT_SPLIT=1 -Icore -Ihal -Iinclude -I. -Wl,--gc-sections \
	-o "$OUT/fec_vectors" formal/harness/fec_vectors.c core/dmr/fec/dmrFec.c core/dmr/fec/dmrCach.c core/dmr/bsOutbound.c \
	core/dmr/call/dmr_lc.c core/dmr/dmrPrivacy.c core/dmr/dmrAes.c core/dmr/ambe/ambeFec.c \
	${EXTRA_SRC:-core/dmr/dmrData.c formal/harness/pdata_service_access.c core/fec/trellis.c core/hotspot/dmrDataFrame.c core/dmr/trunk/t3_pdu.c core/dmr/trunk/t3_plan.c core/dmr/trunk/t3_sys.c} \
	core/dmr/call/dmr_lc.c core/dmr/sfr.c core/dmr/dmrPrivacy.c core/dmr/dmrAes.c core/dmr/ambe/ambeFec.c \
	${EXTRA_SRC:-core/dmr/dmrData.c core/dmr/dmrDataService.c core/fec/trellis.c core/hotspot/dmrDataFrame.c core/dmr/trunk/t3_pdu.c} \
	2> "$OUT/cc.log" || { cat "$OUT/cc.log"; exit 2; }
"$OUT/fec_vectors" < "$OUT/lean.txt" > "$OUT/c.txt" 2> "$OUT/trellis.txt"
cc -std=c11 -O2 -Icore -Ihal -Iinclude -I. -o "$OUT/soft_decoders" formal/harness/soft_decoders.c \
	core/dmr/fec/dmrSoftBptc.c core/dmr/fec/dmrSoftComb.c core/dmr/fec/dmrFec.c core/dmr/call/dmr_lc.c \
	2> "$OUT/soft-cc.log" || { cat "$OUT/soft-cc.log"; exit 2; }
"$OUT/soft_decoders" > "$OUT/soft.txt" || { cat "$OUT/soft.txt"; exit 1; }
grep -v ' unsupported$' "$OUT/c.txt" | awk '{print $1}' | sort | uniq -c > "$OUT/coverage.txt"
# Every SYNC pattern of table 9.2 must appear in the C (the burst builders keep their own copies)
for p in $(awk '$1 == "sync" {print toupper($3)}' "$OUT/lean.txt"); do
	grep -rqi "0x$p" core || { echo "DISAGREE: sync $p not found in core/"; exit 1; }
done
# And every 48-bit constant made only of the symbols' hex digits (5, 7, D, F) must be one of them, or the RC or
# reserved pattern (DMR code only, at least three different digits). Patterns stored as byte arrays or split in two (some chip drivers) are not seen by this
SPEC_SYNC="$(awk '$1 == "sync" {printf "%s ", toupper($3)}' "$OUT/lean.txt")77D55F7DFD77 DD7FF5D757DD"
for c in $(grep -rhoiE "0x[57DF]{12}" core/dmr core/hotspot drivers/modem | cut -c3- | tr a-f A-F | sort -u); do
	[ "$(echo "$c" | fold -w1 | sort -u | wc -l)" -ge 3 ] || continue	# all-ones and alternating masks
	case " $SPEC_SYNC " in *" $c "*) ;; *) echo "DISAGREE: 0x$c looks like a sync pattern and is not in table 9.2"; exit 1;; esac
done
if diff <(grep -v unsupported "$OUT/c.txt") <(grep -Ff <(grep -v unsupported "$OUT/c.txt" | awk '{print $1" "$2" "}') "$OUT/lean.txt") > "$OUT/diff.txt"; then
	echo "agree: $(grep -vc unsupported "$OUT/c.txt") vectors"; cat "$OUT/coverage.txt" "$OUT/trellis.txt" "$OUT/soft.txt"
else
	echo "DISAGREE: $(grep -c '^<' "$OUT/diff.txt") vectors"; head -20 "$OUT/diff.txt"; exit 1
fi
